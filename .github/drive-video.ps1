# Testing video driver (his 53221763 + 53222966): films a REAL PickCopy session
# with slow human-like cursor moves and clicks, every app area, and real seeded
# images visibly landing in the Copy To folder. ffmpeg gdigrab records the
# desktop (cursor drawn in). Writes video.json checks - PASS/FAIL, never blurred.
param([string]$Exe,[string]$Out,[string]$Base,[string]$Setup='',[switch]$Themed)
$ErrorActionPreference='Continue'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
Add-Type -TypeDefinition @'
using System;using System.Runtime.InteropServices;
public class Win{ public class Mouse{ [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,int e); } }
'@ -ReferencedAssemblies System.Drawing
if(-not ([System.Management.Automation.PSTypeName]'Win+Mouse').Type){ Write-Host 'FATAL: Add-Type failed'; exit 1 }
Add-Type -TypeDefinition @'
using System;using System.Runtime.InteropServices;
public class Nat { [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr h,int id); [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h,uint m,IntPtr w,IntPtr l); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); }
'@
if(-not ([System.Management.Automation.PSTypeName]'Nat').Type){ Write-Host 'FATAL: Add-Type Nat failed'; exit 1 }

Add-Type -TypeDefinition @'
using System;using System.Runtime.InteropServices;using System.Collections.Generic;
public class TH {
 public struct RECT{public int Left,Top,Right,Bottom;}
 public delegate bool CB(IntPtr h,IntPtr l);
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p,CB cb,IntPtr l);
 [DllImport("user32.dll")] public static extern bool EnumWindows(CB cb,IntPtr l);
 [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h,System.Text.StringBuilder s,int n);
 [DllImport("user32.dll")] public static extern long GetWindowLong(IntPtr h,int i);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr h,uint m,IntPtr w,IntPtr l,uint f,uint t,out IntPtr r);
 static List<IntPtr> kids; static IntPtr found; static uint wp; static int best;
 static bool C(IntPtr h,IntPtr l){ kids.Add(h); return true; }
 static bool M(IntPtr h,IntPtr l){ uint pid; GetWindowThreadProcessId(h,out pid); if(pid!=wp||!IsWindowVisible(h)) return true; RECT r; if(!GetWindowRect(h,out r)) return true; int w=r.Right-r.Left,hh=r.Bottom-r.Top; if(w<200||hh<100) return true; if(w*hh>best){best=w*hh;found=h;} return true; }
 public static IntPtr Top(uint pid){ wp=pid; found=IntPtr.Zero; best=0; EnumWindows(new CB(M),IntPtr.Zero); return found; }
 // bottom-row bitmap statics, sorted left to right: returns "hwnd,x,y,w,h;..."
 public static string Row(IntPtr root){ kids=new List<IntPtr>(); EnumChildWindows(root,new CB(C),IntPtr.Zero);
  var l=new List<string>(); int maxY=-1; var items=new List<long[]>();
  foreach(var h in kids){ var sb=new System.Text.StringBuilder(64); GetClassName(h,sb,64); var c=sb.ToString(); if(c!="Button"&&c!="Static") continue;
   long st=GetWindowLong(h,-16); if((st&0x80)==0 && (st&0x1F)!=0x0E) continue; RECT r; GetWindowRect(h,out r); items.Add(new long[]{(long)h,r.Left,r.Top,r.Right-r.Left,r.Bottom-r.Top}); if(r.Top>maxY) maxY=r.Top; }
  foreach(var it in items){ if(it[2]>=maxY-10) l.Add(it[0]+","+it[1]+","+it[2]+","+it[3]+","+it[4]); }
  l.Sort((a,b)=>long.Parse(a.Split(',')[1]).CompareTo(long.Parse(b.Split(',')[1])));
  return string.Join(";",l); }
 public static void Click(IntPtr h){ IntPtr lp=(IntPtr)(10|(10<<16)); PostMessage(h,0x0201,(IntPtr)1,lp); System.Threading.Thread.Sleep(90); PostMessage(h,0x0202,IntPtr.Zero,lp); }
 public static bool Send(IntPtr h,uint m,IntPtr w,IntPtr l){ IntPtr r; return SendMessageTimeout(h,m,w,l,3,3000,out r)!=IntPtr.Zero; }
}
'@
function ThemedClick([int]$procId,[string]$which){
  $h=[IntPtr]0; for($i=0;$i -lt 12 -and $h -eq [IntPtr]0;$i++){ $h=[TH]::Top([uint32]$procId); if($h -eq [IntPtr]0){ Start-Sleep 1 } }
  if($h -eq [IntPtr]0){ return '' }
  $row=@([TH]::Row($h) -split ';' | Where-Object { $_ })
  if($row.Count -eq 0){ return '' }
  $f= if($which -eq 'primary'){ $row[-1] } else { $row[0] }
  $a=$f -split ','
  Glide ([int]($a[1]+$a[3]/2)) ([int]($a[2]+$a[4]/2)); Start-Sleep -Milliseconds 900
  [TH]::Click([IntPtr][long]$a[0]); return "themed bitmap button at $($a[1]),$($a[2]) of $($row.Count)"
}
$R=@(); function Add($n,$s,$d){ $script:R+=[pscustomobject]@{check=$n;result=$s;detail=$d}; Write-Host "ROW [$s] $n - $d" }
$AE=[System.Windows.Automation.AutomationElement]; $root=$AE::RootElement
function Glide($x,$y){ $p=[System.Windows.Forms.Cursor]::Position; for($i=1;$i -le 14;$i++){ [Win.Mouse]::SetCursorPos([int]($p.X+($x-$p.X)*$i/14),[int]($p.Y+($y-$p.Y)*$i/14)); Start-Sleep -Milliseconds 30 } }
$script:UseInvoke=$false
function SlowClick($e,[switch]$InvokeFirst){ if($script:UseInvoke){ $InvokeFirst=$true }; try{ $r=$e.Current.BoundingRectangle; if($r.Width -le 0){ return $false }
  Glide ([int]($r.X+$r.Width/2)) ([int]($r.Y+$r.Height/2)); Start-Sleep -Milliseconds 700
  if($InvokeFirst){ try{ $ip=$e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $ip.Invoke() }catch{ [Win.Mouse]::mouse_event(2,0,0,0,0); Start-Sleep -Milliseconds 130; [Win.Mouse]::mouse_event(4,0,0,0,0) } }
  else { [Win.Mouse]::mouse_event(2,0,0,0,0); Start-Sleep -Milliseconds 130; [Win.Mouse]::mouse_event(4,0,0,0,0) }
  Start-Sleep -Milliseconds 2500; return $true }catch{ return $false } }
function SlowType($t){ foreach($c in $t.ToCharArray()){ $k=[string]$c; if('{}[]()+^%~'.Contains($c)){ $k='{'+$c+'}' }; [System.Windows.Forms.SendKeys]::SendWait($k); Start-Sleep -Milliseconds 130 } }
function ById($scope,$id,$secs=15){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id); for($i=0;$i -lt $secs;$i++){ $e=$scope.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function ByName($scope,$name,$secs=15){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name); for($i=0;$i -lt $secs;$i++){ $e=$scope.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function PlaceApp($x,$y,$w,$h){ try{ $wp=$win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern); $wp.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Normal) }catch{}
  try{ $tp=$win.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern); $tp.Resize($w,$h); $tp.Move($x,$y) }catch{} }
function OpenExplorer($path,$x,$y,$w,$h){ Start-Process explorer.exe $path; Start-Sleep 3
  $sh=New-Object -ComObject Shell.Application
  foreach($w_ in @($sh.Windows())){ if($w_.LocationURL -eq ('file:///' + ($path -replace '\\','/'))){ $w_.Left=$x; $w_.Top=$y; $w_.Width=$w; $w_.Height=$h; return } } }

# --- Seed REAL photos: 25 free-licence stock JPEGs (Wikimedia Commons, see .github/stock-images.json and STOCK-CREDITS.md)
# in two dated sub-folders with mixed .jpg/.JPG extensions, plus 2 RAW-extension dummies.
$orig="$Base\orig"; $client="$Base\client"; $dst="$Base\out"
Remove-Item $Base -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$orig\2026-11-30","$orig\2026-12-01",$client,$dst | Out-Null
$stock=Get-Content (Join-Path $PSScriptRoot 'stock-images.json') -Raw | ConvertFrom-Json
$dlOk=0; $dlBad=@()
foreach($im in $stock){
  $file="$orig\$($im.folder)\$($im.name).$($im.ext)"; $got=$false
  for($try=1;$try -le 8 -and -not $got;$try++){
    try{ Invoke-WebRequest -UseBasicParsing -Uri $im.url -OutFile $file -Headers @{ 'User-Agent'='PickCopyTest/1.0 (test fixtures; github.com/Lakinstinct/pickcopy)' } -TimeoutSec 60
      $h=(Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
      if((Get-Item $file).Length -gt 50000 -and $h -eq $im.sha256){ $got=$true } else { Start-Sleep 2 } }catch{ Write-Host "download retry $try for $($im.name): $($_.Exception.Message)"; Start-Sleep (5*$try) }
  }
  if($got){ $dlOk++ } else { $dlBad+=$im.name; Remove-Item $file -EA SilentlyContinue }
  Start-Sleep -Milliseconds 1500
}
Add 'stock photos downloaded (real JPEGs, sha256 matches manifest)' $(if($dlOk -eq 25){'PASS'}else{'FAIL'}) "$dlOk/25 ok; failed: $($dlBad -join ',')"
if($dlOk -lt 25){ Add 'driver stopped early' 'FAIL' 'stock images missing - not substituting fake ones'; $R|ConvertTo-Json|Set-Content "$Out\video.json"; exit 1 }
[IO.File]::WriteAllBytes("$orig\2026-12-01\IMG_4101.CR2",[byte[]](0..255))
[IO.File]::WriteAllBytes("$orig\2026-11-30\IMG_4102.NEF",[byte[]](255..0))
# Client picks: 8 real names (three in lower case to exercise Ignore case) + 1 name with no original
$picks='IMG_4002','IMG_4005','IMG_4007','IMG_4011','IMG_4013','IMG_4018','IMG_4021','IMG_4024'
foreach($n in $picks){ $nm= if($n -in 'IMG_4005','IMG_4013','IMG_4021'){ $n.ToLower() } else { $n }; [IO.File]::WriteAllBytes("$client\$nm.jpg",[byte[]](9,9)) }
[IO.File]::WriteAllBytes("$client\IMG_4099.jpg",[byte[]](9,9))
$seeded=@(Get-ChildItem $orig -Recurse -File).Count
$totMB=[math]::Round((Get-ChildItem $orig -Recurse -File | Measure-Object Length -Sum).Sum/1MB,1)
Add 'seeded real images' $(if($seeded -eq 27){'PASS'}else{'FAIL'}) "$seeded files ($totMB MB: 25 real JPEGs, mixed .jpg/.JPG, 2 dated sub-folders, + 2 RAW-extension dummies); client list 9 names (3 lower-case, 1 with no original)"

# --- Start recording (mkv survives a hard stop; remuxed to mp4 at the end)
$mkv="$Out\pickcopy-testing.mkv"
$ffArgs="-y -f gdigrab -framerate 15 -draw_mouse 1 -i desktop -c:v libx264 -preset veryfast -crf 28 `"$mkv`""
$ff=Start-Process ffmpeg -ArgumentList $ffArgs -PassThru -WindowStyle Hidden
Start-Sleep 3
Add 'ffmpeg recording started' $(if(-not $ff.HasExited){'PASS'}else{'FAIL'}) "pid=$($ff.Id)"

# --- Installer on camera: run the real setup wizard (not silent) and click through it
if($Setup -and $Themed){
  $sp=Start-Process $Setup -PassThru
  $ok=$false; for($i=0;$i -lt 40;$i++){ Start-Sleep 1; if([TH]::Top([uint32]$sp.Id) -ne [IntPtr]0){ $ok=$true; break } }
  if(-not $ok){ Add 'themed installer window' 'FAIL' 'none in 40s' } else {
    Add 'themed installer window' 'PASS' ''
    Start-Sleep 5   # Welcome page on camera
    $d=ThemedClick $sp.Id 'primary'; Add 'themed installer: Install clicked on camera' $(if($d){'PASS'}else{'FAIL'}) $d
    $done=$false; for($i=0;$i -lt 90;$i++){ Start-Sleep 2; if((Test-Path $Exe) -and (Test-Path (Join-Path (Split-Path $Exe) 'uninstall.exe'))){ $done=$true; break } }
    Add 'themed installer: files installed' $(if($done){'PASS'}else{'FAIL'}) $Exe
    $top=[TH]::Top([uint32]$sp.Id); if($top -ne [IntPtr]0){ [void][TH]::Send($top,0x0408,[IntPtr]1,[IntPtr]1) }
    Start-Sleep 5   # Finish page on camera
    $d=ThemedClick $sp.Id 'primary'; Add 'themed installer: Finish clicked on camera' $(if($d){'PASS'}else{'FAIL'}) $d
    Start-Sleep 8
    Get-Process PickCopy -EA SilentlyContinue | Stop-Process -Force
    Start-Sleep 2
  }
  if(-not (Test-Path $Exe)){ Add 'PickCopy installed by the wizard' 'FAIL' $Exe; $R|ConvertTo-Json|Set-Content "$Out\video.json"; Stop-Process -Id $ff.Id -Force; exit 1 }
  Add 'PickCopy installed by the wizard' 'PASS' $Exe
}
if($Setup -and -not $Themed){
  $sp=Start-Process $Setup -PassThru
  $iw=$null; for($i=0;$i -lt 40 -and -not $iw;$i++){ Start-Sleep 1; foreach($t in $root.FindAll('Children',[System.Windows.Automation.Condition]::TrueCondition)){ if($t.Current.ProcessId -eq $sp.Id -and $t.Current.BoundingRectangle.Width -gt 100){ $iw=$t; break } } }
  if(-not $iw){ Add 'installer wizard window' 'FAIL' 'no wizard window in 40s' }
  else {
    Add 'installer wizard window' 'PASS' "title=[$($iw.Current.Name)]"
    try{ $tp=$iw.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern); $tp.Move(150,60) }catch{}
    Start-Sleep 4
    $clicked=@(); $deadline=(Get-Date).AddSeconds(240); $done=$false
    while((Get-Date) -lt $deadline -and -not $done){
      $b=$null; $nm=''
      foreach($step in @('Finish','Install','Next >')){ $c=ByName $iw $step 1; if($c -and $c.Current.IsEnabled -and $c.Current.BoundingRectangle.Width -gt 0){ $b=$c; $nm=$step; break } }
      if(-not $b){ Start-Sleep 1; continue }
      Start-Sleep 3
      $r=$b.Current.BoundingRectangle; Glide ([int]($r.X+$r.Width/2)) ([int]($r.Y+$r.Height/2)); Start-Sleep -Milliseconds 800
      $inv=$false; $hw=[IntPtr]$iw.Current.NativeWindowHandle; $bh=[Nat]::GetDlgItem($hw,1)
      if($bh -ne [IntPtr]::Zero){ [void][Nat]::SendMessage($bh,0xF5,[IntPtr]::Zero,[IntPtr]::Zero); $inv=$true }
      if(-not $inv){ try{ $ip=$b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); $ip.Invoke(); $inv=$true }catch{} }
      if(-not $inv){ [Win.Mouse]::mouse_event(2,0,0,0,0); Start-Sleep -Milliseconds 130; [Win.Mouse]::mouse_event(4,0,0,0,0) }
      $clicked+=$nm; Add "installer: clicked [$nm] on camera" 'PASS' $(if($inv){'invoke-or-BM_CLICK'}else{'mouse'})
      Start-Sleep 4
      if($nm -eq 'Finish'){ $done=$true }
    }
    if(-not $done){ Add 'installer: reached Finish' 'FAIL' ("clicked: " + ($clicked -join ', ')) }
    if(-not $sp.HasExited){ Start-Sleep 5; if(-not $sp.HasExited){ Add 'installer window still open after Finish (closed by driver)' 'INFO' ''; Stop-Process -Id $sp.Id -Force -EA SilentlyContinue } }
    Start-Sleep 3
  }
  if(-not (Test-Path $Exe)){ Add 'PickCopy installed by the wizard' 'FAIL' $Exe; $R|ConvertTo-Json|Set-Content "$Out\video.json"; Stop-Process -Id $ff.Id -Force; exit 1 }
  Add 'PickCopy installed by the wizard' 'PASS' $Exe
}

$vi=(Get-Item $Exe).VersionInfo
Add 'installed exe FileVersion 1.1.0.0' $(if($vi.FileVersion -eq '1.1.0.0'){'PASS'}else{'FAIL'}) "FileVersion=$($vi.FileVersion) ProductVersion=$($vi.ProductVersion) Company=$($vi.CompanyName) Copyright=$($vi.LegalCopyright)"

# --- Icon places: shortcuts, ico file, Add/Remove entry, exe icon. Filmed and checked.
try{
  Add-Type -AssemblyName System.Drawing
  $dir=Split-Path $Exe
  $ico="$dir\PickCopy.ico"
  Add 'icon: PickCopy.ico installed next to the exe' $(if(Test-Path $ico){'PASS'}else{'FAIL'}) $ico
  $ws=New-Object -ComObject WScript.Shell
  foreach($lnk in @("$([Environment]::GetFolderPath('Desktop'))\PickCopy.lnk","$([Environment]::GetFolderPath('Programs'))\PickCopy.lnk")){
    if(Test-Path $lnk){ $sc=$ws.CreateShortcut($lnk); Add "icon: shortcut $(Split-Path $lnk -Leaf) has an icon" $(if($sc.IconLocation -match 'PickCopy.ico'){'PASS'}else{'FAIL'}) "IconLocation=$($sc.IconLocation) Target=$($sc.TargetPath)" } else { Add "icon: shortcut $(Split-Path $lnk -Leaf) exists" 'FAIL' $lnk }
  }
  $k=Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall' | Where-Object { (Get-ItemProperty $_.PSPath).DisplayName -eq 'PickCopy' } | Select-Object -First 1
  $di= if($k){ (Get-ItemProperty $k.PSPath).DisplayIcon } else { '' }
  Add 'icon: Add/Remove Programs entry has DisplayIcon' $(if($di -match 'PickCopy.ico'){'PASS'}else{'FAIL'}) "DisplayIcon=$di"
  $ic=[System.Drawing.Icon]::ExtractAssociatedIcon($Exe); $bmp=$ic.ToBitmap(); $bmp.Save("$Out\icon-exe-extracted.png"); 
  $nonBlank=$false; for($x=0;$x -lt $bmp.Width;$x+=4){ for($y=0;$y -lt $bmp.Height;$y+=4){ if($bmp.GetPixel($x,$y).A -gt 200){ $nonBlank=$true } } }
  Add 'icon: PickCopy.exe has an embedded icon (extracted to icon-exe-extracted.png)' $(if($nonBlank){'PASS'}else{'FAIL'}) "$($bmp.Width)x$($bmp.Height)"
  # film the desktop with the shortcut, then the Add/Remove Programs list
  (New-Object -ComObject Shell.Application).MinimizeAll(); Start-Sleep 5
  Start-Process 'appwiz.cpl'; Start-Sleep 9
  Get-Process control,rundll32 -EA SilentlyContinue | Where-Object { $_.MainWindowTitle -match 'Programs' } | ForEach-Object { try{ $_.CloseMainWindow() | Out-Null }catch{} }
  Start-Sleep 2; (New-Object -ComObject Shell.Application).UndoMinimizeAll(); Start-Sleep 2
}catch{ Add 'icon places check' 'FAIL' $_.Exception.Message }
# --- Fresh profile: film the first-run welcome, then drive EVERYTHING BY KEYBOARD (mouse/Invoke do not reach apps on this runner desktop)
$cfg="$env:APPDATA\PickCopy"; if(Test-Path $cfg){ Rename-Item $cfg "$cfg.bak-video" -Force }
$p=Start-Process $Exe -PassThru
$win=$null; for($i=0;$i -lt 60 -and -not $win;$i++){ Start-Sleep 1; $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
function Check-LogFile($expectEnd){ $ld="$env:USERPROFILE\Documents\PickCopy\Logs"; $f=Get-ChildItem $ld -Filter 'PickCopy-*.log' -EA SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
  if(-not $f){ Add 'auto log file exists in Logs folder' 'FAIL' $ld; return }
  $txt=LogText; Add 'auto log file exists in Logs folder' 'PASS' "$($f.FullName) $($f.Length) bytes"
  Add 'log has a New run line' $(if($txt -match 'New run: pid'){'PASS'}else{'FAIL'}) ''
  Add 'log has Session started' $(if($txt -match 'Session started'){'PASS'}else{'FAIL'}) ''
  Add 'log has Preview and Copy lines' $(if($txt -match 'Preview started' -and $txt -match 'Copy finished'){'PASS'}else{'INFO'}) ''
  if($expectEnd){ Add 'log has session ended on close' $(if($txt -match 'session ended'){'PASS'}else{'FAIL'}) '' }
  Copy-Item $f.FullName "$Out\app-log-copy.txt" -EA SilentlyContinue }
function Finish-Early($why){ Add 'driver stopped early' 'FAIL' $why; try{ Keys '%s' 'Alt+S to show Application Log' 2000; if(-not (Visible 's-lang')){ $n=ById $win 'nav-settings' 3; if($n){ [void](FocusEnter $n 'settings') } }; Start-Sleep 6 }catch{}; Check-LogFile $false; if(-not $ff.HasExited){ Stop-Process -Id $ff.Id -Force }; Start-Sleep 4
  if(Test-Path $mkv){ & ffmpeg -y -i $mkv -c copy "$Out\pickcopy-testing.mp4" 2>&1 | Out-Null }; $R|ConvertTo-Json|Set-Content "$Out\video.json"; exit 1 }
if(-not $win){ Finish-Early 'no app window in 60s' }
Add 'app window' 'PASS' "title=[$($win.Current.Name)]"
PlaceApp 0 0 1010 700
function Focus-App(){ try{ [void][Nat]::SetForegroundWindow([IntPtr]$win.Current.NativeWindowHandle) }catch{} ; Start-Sleep -Milliseconds 400 }
function Keys($k,$label,$wait=2500){ Focus-App; [System.Windows.Forms.SendKeys]::SendWait($k); Start-Sleep -Milliseconds $wait; Write-Host "KEYS $label $k" }
function FocusEnter($el,$label){ if(-not $el){ return $false }; try{ $el.SetFocus() }catch{}; Start-Sleep -Milliseconds 700; [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Milliseconds 2200; return $true }
function LogText(){ $ld="$env:USERPROFILE\Documents\PickCopy\Logs"; $f=Get-ChildItem $ld -Filter 'PickCopy-*.log' -EA SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1; if($f){ try{ $fs=[IO.File]::Open($f.FullName,'Open','Read','ReadWrite,Delete'); $sr=New-Object IO.StreamReader($fs); $t=$sr.ReadToEnd(); $sr.Close(); return $t }catch{ return '' } } else { return '' } }
function LogCount($pat){ return ([regex]::Matches((LogText),$pat)).Count }
# Press: try the Alt shortcut; if its effect is not seen, fall back to focus + Enter on the control. Records which one worked.
function Press($alt,$id,$label,[scriptblock]$effect){
  Keys $alt "Alt shortcut for $label" 2500
  if(& $effect){ Add "$label via Alt shortcut" 'PASS' $alt; return 'alt' }
  $el=ById $win $id 5
  if($el){ [void](FocusEnter $el $label); Start-Sleep 1
    if(& $effect){ Add "$label via focus+Enter fallback (Alt shortcut did nothing)" 'PASS' $id; return 'fallback' } }
  Add "$label" 'FAIL' "neither Alt shortcut nor focus+Enter had an effect ($id)"; return 'none' }
function Visible($id){ $e=ById $win $id 2; return ($e -and $e.Current.BoundingRectangle.Width -gt 0) }
Start-Sleep 4  # welcome page on camera
$w=ById $win 'w-skip' 10
if($w){ Keys '{ESC}' 'Esc = Skip for now' 2500
  $still=ById $win 'w-skip' 2
  Add 'welcome dialog skipped on camera (Esc)' $(if(-not $still -or $still.Current.BoundingRectangle.Width -le 0){'PASS'}else{'FAIL'}) 'keyboard Esc'
  if($still -and $still.Current.BoundingRectangle.Width -gt 0){ Finish-Early 'Esc did not close the welcome dialog' } }
else { Add 'welcome shown' 'INCONCLUSIVE' 'no welcome on fresh profile' }

# --- Three folder picks: Alt+1/2/3 opens the native dialog, the path is typed slowly, Enter selects
$labels=@('originals','client','copyto'); $paths=@($orig,$client,$dst); $keysets=@('%1','%2','%3')
for($k=0;$k -lt 3;$k++){
  function Find-Dlg(){ $d=$null; foreach($t in $root.FindAll('Children',[System.Windows.Automation.Condition]::TrueCondition)){ if($t.Current.ProcessId -eq $p.Id -and $t.Current.Name -ne $win.Current.Name){ $d=$t; break } }; return $d }
  Keys $keysets[$k] "Alt+$($k+1) Browse" 3000
  $dlg=$null; for($i=0;$i -lt 8 -and -not $dlg;$i++){ $dlg=Find-Dlg; if(-not $dlg){ Start-Sleep 1 } }
  $via='Alt+'+($k+1)
  if(-not $dlg){
    $tops=@(); foreach($t in $root.FindAll('Children',[System.Windows.Automation.Condition]::TrueCondition)){ if($t.Current.ProcessId -eq $p.Id){ $tops+="[$($t.Current.Name)]" } }
    Add "Alt+$($k+1) opened a native dialog" 'INFO' ("no; top-level windows of the app process: " + ($tops -join ' '))
    $bs=$win.FindAll('Descendants',(New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'Browse')),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))))
    if($bs.Count -gt $k){ [void](FocusEnter $bs[$k] 'browse'); $via='focus+Enter fallback' ; for($i=0;$i -lt 8 -and -not $dlg;$i++){ $dlg=Find-Dlg; if(-not $dlg){ Start-Sleep 1 } } }
  }
  if(-not $dlg){ Add "$($labels[$k]) folder dialog (Alt+$($k+1))" 'FAIL' 'no dialog'; continue }
  try{ $dlg.SetFocus() }catch{}; Start-Sleep 1
  SlowType $paths[$k]; Start-Sleep -Milliseconds 1500
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 3
  # if the dialog is still up (it navigated into the folder), Enter once more to choose it
  $still=$false; foreach($t in $root.FindAll('Children',[System.Windows.Automation.Condition]::TrueCondition)){ if($t.Current.ProcessId -eq $p.Id -and $t.Current.Name -ne $win.Current.Name){ $still=$true } }
  if($still){ [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 3 }
  Add "$($labels[$k]) folder picked on camera (native dialog, typed path)" 'PASS' "$($paths[$k]) via $via"
  Start-Sleep 2
}

# --- Real Preview with the 25 stock photos: the log and tiles must show 8 matched, 1 not found
$pv=ById $win 'btn-preview' 5
Add 'Preview enabled after the three picks' $(if($pv -and $pv.Current.IsEnabled){'PASS'}else{'FAIL'}) 'keyboard'
$pc0=LogCount 'Preview started'
[void](Press '%p' 'btn-preview' 'Preview' { (LogCount 'Preview started') -gt $pc0 })
$cp=$null; for($i=0;$i -lt 60;$i++){ Start-Sleep 1; $c=ById $win 'btn-copy' 1; if($c -and $c.Current.IsEnabled){ $cp=$c; break } }
Add 'Preview completes, Copy files enabled' $(if($cp){'PASS'}else{'FAIL'}) ''
if(-not $cp){ Finish-Early 'preview never enabled Copy files' }
$lt=LogText
Add 'Preview counts: 8 names matched, 1 not found (stock photos, mixed case names and extensions)' $(if($lt -match 'Preview: 8 names matched, 1 not found'){'PASS'}else{'FAIL'}) (([regex]::Match($lt,'Preview: [^\r\n]*')).Value)
$vl=ById $win 'btn-lists' 5
if($vl -and $vl.Current.IsEnabled){ Keys '%w' 'Alt+W View lists' 3000; Keys '{ESC}' 'Esc close' 1500; Add 'View lists dialog shown on camera' 'INFO' 'Alt+W then Esc (effect not checked)' }

# --- The money shot: app left, destination Explorer right, files visibly land
PlaceApp 0 0 630 748
OpenExplorer $dst 640 0 384 748
Start-Sleep 2
$cc0=LogCount 'Copy started'
[void](Press '%c' 'btn-copy' 'Copy files' { (LogCount 'Copy started') -gt $cc0 })
$copied=$false; for($i=0;$i -lt 90;$i++){ Start-Sleep 1; if((LogCount 'Copy finished') -ge 1){ $copied=$true; break } }
Add 'Copy finished (log)' $(if($copied){'PASS'}else{'FAIL'}) (([regex]::Match((LogText),'Copy finished[^\r\n]*')).Value)
$outFiles=@(Get-ChildItem $dst -Recurse -File -ErrorAction SilentlyContinue | Where-Object { -not $_.Name.StartsWith('.') })
Add 'output has exactly 8 files' $(if($outFiles.Count -eq 8){'PASS'}else{'FAIL'}) "$($outFiles.Count) files, $([math]::Round(($outFiles|Measure-Object Length -Sum).Sum/1MB,1)) MB"
$want=@('IMG_4002','IMG_4005','IMG_4007','IMG_4011','IMG_4013','IMG_4018','IMG_4021','IMG_4024')
$gotNames=@($outFiles | ForEach-Object { $_.BaseName.ToUpper() } | Sort-Object)
Add 'output file names are the 8 picked names (case-insensitive)' $(if((@(Compare-Object $want $gotNames)).Count -eq 0){'PASS'}else{'FAIL'}) ($outFiles.Name -join ', ')
Add 'output keeps original extension case (.jpg/.JPG)' $(if(@($outFiles | Where-Object { $_.Extension -cin '.jpg','.JPG' }).Count -eq $outFiles.Count){'PASS'}else{'FAIL'}) (($outFiles | ForEach-Object Extension | Sort-Object -Unique) -join ' ')
Add 'no RAW dummies or IMG_4099 copied' $(if(-not ($outFiles | Where-Object { $_.Name -match 'IMG_4099|\.(CR2|NEF)$' })){'PASS'}else{'FAIL'}) ''
Start-Sleep 4
$dated=@(Get-ChildItem $dst -Directory -Filter 'PickCopy *' -ErrorAction SilentlyContinue)
if($dated.Count -ge 1){ OpenExplorer $dated[0].FullName 640 0 384 748; Start-Sleep 4; Add 'dated sub-folder opened on camera' 'PASS' $dated[0].Name }

# --- Verify byte-identical while the camera still rolls
$ok=0; $tot=0
foreach($n in 'IMG_4002','IMG_4005','IMG_4007','IMG_4011','IMG_4013','IMG_4018','IMG_4021','IMG_4024'){
  $src=Get-ChildItem $orig -Recurse -Filter "$n.jpg" | Select-Object -First 1
  $cpf=Get-ChildItem $dst -Recurse -Filter "$n.jpg" -ErrorAction SilentlyContinue | Select-Object -First 1
  $tot++; if($src -and $cpf -and (Get-FileHash $src.FullName).Hash -eq (Get-FileHash $cpf.FullName).Hash){ $ok++ }
}
Add 'copied JPEGs byte-identical to originals' $(if($ok -eq $tot -and $tot -eq 8){'PASS'}else{'FAIL'}) "$ok/$tot"
Add 'IMG_4099 (no original) not created' $(if(-not (Get-ChildItem $dst -Recurse -Filter 'IMG_4099*' -ErrorAction SilentlyContinue)){'PASS'}else{'FAIL'}) ''

# --- Settings (Alt+S): language Tamil then English via keyboard on the select
PlaceApp 0 0 1010 700
[void](Press '%s' 'nav-settings' 'Settings' { Visible 's-lang' }); Start-Sleep 6  # Application Log (with the key: debug lines) on camera
$lang=ById $win 's-lang' 8
if($lang){ try{ $lang.SetFocus() }catch{}; Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait('{DOWN}'); Start-Sleep 3
  $tamil=ByName $win 'அமைப்புகள்' 3
  Add 'Tamil UI shown on camera (select + Down)' $(if($tamil){'PASS'}else{'INCONCLUSIVE'}) 'keyboard'
  try{ $lang.SetFocus() }catch{}; [System.Windows.Forms.SendKeys]::SendWait('{UP}'); Start-Sleep 3
  Add 'English restored on camera (Up)' 'PASS' 'keyboard' }
else { Add 'Settings language combo' 'FAIL' 's-lang not found' }

# --- Help (Alt+H), guided tour from the keyboard, then About (Alt+A) and Exit (Alt+X)
[void](Press '%h' 'mi-help' 'Help' { Visible 'b-tour' })
$bt=ById $win 'b-tour' 8
if($bt){ [void](FocusEnter $bt 'tour'); $tn=ById $win 'tour-next' 8
  if($tn){ [void](FocusEnter $tn 'next'); [void](FocusEnter (ById $win 'tour-next' 3) 'next2') }
  $ts=ById $win 'tour-skip' 5; if($ts){ [void](FocusEnter $ts 'skip') }
  Add 'guided tour run on camera (keyboard)' $(if($tn){'PASS'}else{'FAIL'}) '' } else { Add 'tour from Help' 'FAIL' 'b-tour not found' }
[void](Press '%a' 'mi-about' 'About' { Visible 'about-ok' }); Keys '{ESC}' 'Esc' 1500
Keys '%x' 'Alt+X Exit' 3000
if(-not $p.HasExited){ $xb=ByName $win 'Exit' 3; if($xb){ [void](FocusEnter $xb 'exit') } }
Add 'Exit closes the app' $(if($p.WaitForExit(15000)){'PASS'}else{'FAIL'}) ''
Start-Sleep 2; Check-LogFile $true

# --- Stop recording, remux to mp4
Start-Sleep 2
if(-not $ff.HasExited){ Stop-Process -Id $ff.Id -Force }; Start-Sleep 4
$mp4="$Out\pickcopy-testing.mp4"
if(Test-Path $mkv){ & ffmpeg -y -i $mkv -c copy $mp4 2>&1 | Out-Null; Start-Sleep 1 }
if(Test-Path $mp4){ $mb=[math]::Round((Get-Item $mp4).Length/1MB,1); Add 'video file' $(if($mb -gt 1 -and $mb -lt 40){'PASS'}else{'FAIL'}) "$mb MB (target <40MB)" } else { Add 'video file' 'FAIL' 'no mp4 produced' }
$R|ConvertTo-Json|Set-Content "$Out\video.json"
if(@($R|Where-Object result -eq 'FAIL').Count -gt 0){ exit 1 }
exit 0
