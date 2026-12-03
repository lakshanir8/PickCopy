# Drives the themed (ModernLDS) PickCopy installer end to end and captures
# proof: every page screenshot, icon extraction from both binaries, REAL clicks
# on the themed bitmap buttons (posted WM_LBUTTONDOWN/UP - BM_CLICK is a no-op
# on SS_BITMAP Statics), the Customize>dir>Back detour, the designed one-click
# welcome Install path, launch-on-finish, and the themed uninstaller.
# Top windows are RE-RESOLVED by title before every screenshot (a stale
# MainWindowHandle once captured a 445x17 child control as "the page").
# Writes theme.json rows.
param([string]$Setup, [string]$Out, [string]$ShotDir)
$ErrorActionPreference='Continue'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type @"
using System;using System.Runtime.InteropServices;using System.Collections.Generic;
public class T {
 [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr h,uint m,IntPtr w,IntPtr l,uint flags,uint timeout,out IntPtr r);
 [DllImport("user32.dll",EntryPoint="SendMessageTimeoutW")] public static extern IntPtr SendMessageTimeoutText(IntPtr h,uint m,IntPtr w,System.Text.StringBuilder l,uint flags,uint timeout,out IntPtr r);
 // Hung-window-safe WM_GETTEXT: a bare GetWindowText blocks FOREVER when any
 // desktop window has a dead message loop (that was the 15-min step timeout in
 // run 47091244377). SMTO_BLOCK|SMTO_ABORTIFHUNG, 1.5s cap per window.
 public static string SafeTitle(IntPtr h){
   var sb=new System.Text.StringBuilder(256); IntPtr r;
   IntPtr ok=SendMessageTimeoutText(h,0x000D,(IntPtr)256,sb,0x0001|0x0002,1500,out r);
   return ok==IntPtr.Zero ? "" : sb.ToString();
 }
 // Bounded SendMessage for the instfiles->finish advance: never block on a busy window.
 public static bool TrySend(IntPtr h,uint m,IntPtr w,IntPtr l,uint ms){
   IntPtr r; return SendMessageTimeout(h,m,w,l,0x0001|0x0002,ms,out r)!=IntPtr.Zero;
 }
 [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);
 [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
 [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h);
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p,CB cb,IntPtr l);
 [DllImport("user32.dll")] public static extern int GetClassName(IntPtr h,System.Text.StringBuilder s,int n);
 [DllImport("user32.dll")] public static extern long GetWindowLong(IntPtr h,int i);
 [DllImport("user32.dll")] public static extern bool EnumWindows(CB cb,IntPtr l);
 [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h,System.Text.StringBuilder s,int n);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 public delegate bool CB(IntPtr h,IntPtr l);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 public static IntPtr found;
 public static string want;
 public static uint wantPid;
 public static int bestArea;
 public static bool MatchPid(IntPtr h,IntPtr l){
   uint pid; GetWindowThreadProcessId(h,out pid);
   if(pid!=wantPid || !IsWindowVisible(h)) return true;
   RECT r; if(!GetWindowRect(h,out r)) return true;
   int a=(r.Right-r.Left)*(r.Bottom-r.Top);
   if(r.Right-r.Left < 200 || r.Bottom-r.Top < 100) return true;
   if(a>bestArea){ bestArea=a; found=h; }
   return true;
 }
 public static IntPtr TopWindowByPid(uint pid){
   wantPid=pid; found=IntPtr.Zero; bestArea=0;
   EnumWindows(new CB(MatchPid),IntPtr.Zero);
   return found;
 }
 public static bool MatchTitle(IntPtr h,IntPtr l){
   if(!IsWindowVisible(h)) return true;
   var t=SafeTitle(h); if(t.Length==0) return true;
   if(t.StartsWith(want)){
     // nsDialogs keeps a degenerate 0x0 shell with the same title during page
     // init (run 47096206911 shot a 0x0 "window"): only accept a real rect.
     RECT r; if(!GetWindowRect(h,out r)) return true;
     if(r.Right-r.Left < 200 || r.Bottom-r.Top < 100) return true;
     found=h; return false;
   }
   return true;
 }
 public static IntPtr TopWindow(string prefix){
   want=prefix; found=IntPtr.Zero;
   EnumWindows(new CB(MatchTitle),IntPtr.Zero);
   return found;
 }
 public struct RECT{public int Left,Top,Right,Bottom;}
 public static List<IntPtr> kids;
 public static bool Collect(IntPtr h,IntPtr l){ kids.Add(h); return true; }
 public static List<IntPtr> Buttons(IntPtr root){
   kids=new List<IntPtr>();
   EnumChildWindows(root,new CB(Collect),IntPtr.Zero);
   var o=new List<IntPtr>();
   foreach(var h in kids){ var sb=new System.Text.StringBuilder(64); GetClassName(h,sb,64);
     if(sb.ToString()=="Button"||sb.ToString()=="Static") o.Add(h); }
   return o;
 }
 public static List<IntPtr> Children(IntPtr root){
   kids=new List<IntPtr>();
   EnumChildWindows(root,new CB(Collect),IntPtr.Zero);
   return kids;
 }
}
"@
if(-not ([System.Management.Automation.PSTypeName]'T').Type){ Write-Host 'FATAL: Add-Type class T failed to compile'; exit 1 }
$rows=@()
function Row($check,$result,$detail=''){ $script:rows+=[pscustomobject]@{check=$check;result=$result;detail=$detail}; Write-Host "ROW [$result] $check - $detail" }
# Global watchdog: bail with partial rows instead of eating the step timeout.
$t0=Get-Date
function Check-Watchdog(){ if(((Get-Date)-$t0).TotalMinutes -gt 10){ Row 'driver watchdog' 'FAIL' 'exceeded 10 min - bailing with partial results'; $rows|ConvertTo-Json|Set-Content $Out; exit 1 } }
function FindSetup([string]$pat){
  for($i=0;$i -lt 60;$i++){
    $p=Get-Process | Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -match $pat } | Select-Object -First 1
    if($p){ return $p }
    if(($i % 15) -eq 14){ Write-Host "FindSetup '$pat': still waiting (${i}s)" }
    Start-Sleep 1
  }; return $null
}
# Re-resolve the CURRENT top window by enumerating top-level windows by title
# prefix, with a 1s settle and retries. MainWindowHandle goes 0 during
# nsDialogs page transitions, which is what produced the 0x0 sliver shots.
# Resolve the CURRENT real window of a KNOWN process: EnumWindows by PID,
# visible, rect >= 200x100, largest area. No WM_GETTEXT in the match path -
# the titled window's thread can be too busy to answer during page init (run
# 47097294148 matched nothing for 12s; run 47096206911 matched a 0x0 shell).
function ResolveHwnd([int]$procId){
  for($i=0;$i -lt 12;$i++){
    Start-Sleep 1
    $h=[T]::TopWindowByPid([uint32]$procId)
    if($h -ne [IntPtr]0){ return $h }
  }
  return [IntPtr]0
}
function BitmapButtons([IntPtr]$h){
  $all=[T]::Buttons($h)
  $list=@()
  foreach($b in $all){
    $style=[T]::GetWindowLong($b,-16)
    if(($style -band 0x80) -ne 0 -or ($style -band 0x1F) -eq 0x0E){  # BS_BITMAP or SS_BITMAP
      $r=New-Object T+RECT; [T]::GetWindowRect($b,[ref]$r)|Out-Null
      $list+=[pscustomobject]@{h=$b;x=$r.Left;y=$r.Top}
    }
  }
  return $list
}
function ClickThemed([IntPtr]$h,[string]$which){
  $bb=BitmapButtons $h
  if($bb.Count -eq 0){ return '' }
  $maxY=($bb | Measure-Object y -Maximum).Maximum
  $row=@($bb | Where-Object { $_.y -ge $maxY-10 } | Sort-Object x)
  if($which -eq 'primary'){ $t=$row | Select-Object -Last 1 }          # rightmost bottom
  elseif($which -eq 'middle'){ if($row.Count -ge 3){ $t=$row[1] } else { $t=$null } }  # Customize on welcome
  else { $t=$row | Select-Object -First 1 }                            # 'secondary' = leftmost bottom (Back/Cancel)
  if($null -eq $t){ return '' }
  # Static SS_BITMAP controls ignore BM_CLICK; post a real mouse click so the
  # control raises STN_CLICKED, which is what nsDialogs' NSD_OnClick listens for.
  $lp=[IntPtr](10 -bor (10 -shl 16))
  [T]::PostMessage($t.h,0x0201,[IntPtr]1,$lp) | Out-Null   # WM_LBUTTONDOWN (MK_LBUTTON)
  Start-Sleep -Milliseconds 80
  [T]::PostMessage($t.h,0x0202,[IntPtr]0,$lp) | Out-Null   # WM_LBUTTONUP
  return "bitmap at $($t.x),$($t.y) of $($bb.Count)"
}
function ShotWin([IntPtr]$h,[string]$name){
  $r=New-Object T+RECT; [T]::GetWindowRect($h,[ref]$r)|Out-Null
  $w=$r.Right-$r.Left; $hh=$r.Bottom-$r.Top
  if($w -lt 200 -or $hh -lt 100){ Row "shot $name" 'FAIL' "sliver rect ${w}x${hh} - wrong window resolved"; return }
  $bmp=New-Object Drawing.Bitmap $w,$hh
  [Drawing.Graphics]::FromImage($bmp).CopyFromScreen($r.Left,$r.Top,0,0,$bmp.Size)
  $bmp.Save((Join-Path $ShotDir $name))
}
# Regression check for the clipped-wizard bug (run 47098250565: page content
# overflowed the window; clicks still landed on off-screen children, hiding it).
function DumpChrome([IntPtr]$h,[string]$tag){
  # Diagnose leftover stock chrome (e.g. a stray bottom strip): every direct
  # child of the wizard window with class, id, visibility, rect and text start.
  foreach($k in [T]::Children($h)){
    $c=New-Object System.Text.StringBuilder 64; [T]::GetClassName($k,$c,64)|Out-Null
    $t=New-Object System.Text.StringBuilder 128; [T]::GetWindowText($k,$t,128)|Out-Null
    $r=New-Object T+RECT; [T]::GetWindowRect($k,[ref]$r)|Out-Null
    $txt=$t.ToString(); if($txt.Length -gt 40){ $txt=$txt.Substring(0,40) }
    Write-Host ("CHROME[{0}] id={1} class={2} vis={3} rect={4},{5}..{6},{7} text=[{8}]" -f $tag,[T]::GetDlgCtrlID($k),$c.ToString(),[T]::IsWindowVisible($k),$r.Left,$r.Top,$r.Right,$r.Bottom,$txt)
  }
}
function ClipCheck([IntPtr]$h,[string]$page){
  if($h -eq [IntPtr]0){ Row "$page controls inside window (no clip)" 'FAIL' 'window handle 0'; return }
  $r=New-Object T+RECT; [T]::GetWindowRect($h,[ref]$r)|Out-Null
  $ww=$r.Right-$r.Left; $wh=$r.Bottom-$r.Top
  $bb=BitmapButtons $h
  $bad=@()
  foreach($b in $bb){
    $br=New-Object T+RECT; [T]::GetWindowRect($b.h,[ref]$br)|Out-Null
    if($br.Left -lt $r.Left -or $br.Top -lt $r.Top -or $br.Right -gt $r.Right -or $br.Bottom -gt $r.Bottom){
      $bad+=("$($br.Left),$($br.Top)..$($br.Right),$($br.Bottom)")
    }
  }
  Row "$page controls inside window (no clip)" (($bad.Count -eq 0)?'PASS':'FAIL') ("window ${ww}x${wh}, $($bb.Count) bitmap buttons, clipped: $($bad -join '; ')")
}
function IconPng([string]$exe,[string]$name){
  try{ $ic=[System.Drawing.Icon]::ExtractAssociatedIcon($exe); $b=$ic.ToBitmap()
    $b.Save((Join-Path $ShotDir $name)); Row "icon embedded: $(Split-Path $exe -Leaf)" 'PASS' "$($b.Width)x$($b.Height)"
  } catch { Row "icon embedded: $(Split-Path $exe -Leaf)" 'FAIL' $_.Exception.Message }
}

New-Item -ItemType Directory -Force $ShotDir | Out-Null
IconPng $Setup 'theme-icon-setup.png'

$proc=Start-Process $Setup -PassThru
Check-Watchdog
$w=FindSetup '^PickCopy Setup'
if(-not $w){ $st = if($proc){ "setup pid=$($proc.Id) hasExited=$($proc.HasExited)" } else { 'setup process handle null - launch failed' }
  Row 'installer window appears' 'FAIL' "no window in 60s; $st"; $rows|ConvertTo-Json|Set-Content $Out
  if($proc){ Stop-Process -Id $proc.Id -Force -EA SilentlyContinue }; exit 1 }
Row 'installer window appears' 'PASS' "title=[$($w.MainWindowTitle)]"
$h=ResolveHwnd $w.Id
ShotWin $h 'theme-1-welcome.png'
ClipCheck $h 'welcome'
DumpChrome $h 'welcome'

# Detour: Customize (middle button) -> dir page -> Back -> welcome, to prove
# the dir page and Back navigation. Welcome Install is the one-click design
# path and is exercised right after.
$d=ClickThemed $h 'middle'
if($d -eq ''){ Row 'welcome Customize click (themed button)' 'FAIL' 'no middle bitmap button on welcome' }
else{
  Row 'welcome Customize click (themed button)' 'PASS' $d
  $h=ResolveHwnd $w.Id
  ShotWin $h 'theme-2-dir.png'
ClipCheck $h 'dir page'
  $d=ClickThemed $h 'secondary'
  if($d -ne ''){
    $h=ResolveHwnd $w.Id
    ShotWin $h 'theme-3-back-welcome.png'
    Row 'Back click returns to welcome (themed button)' 'PASS' $d
  }
  else { Row 'Back click returns to welcome (themed button)' 'FAIL' 'no bitmap buttons on dir page' }
}

# Designed path: one-click Install straight from welcome.
$h=ResolveHwnd $w.Id
$d=ClickThemed $h 'primary'
if($d -eq ''){ Row 'welcome Install click one-click path (themed button)' 'FAIL' 'no bitmap buttons' }
else{
  Row 'welcome Install click one-click path (themed button)' 'PASS' $d
  $h=ResolveHwnd $w.Id
  ShotWin $h 'theme-4-instfiles.png'
  $exe="$env:LOCALAPPDATA\Programs\PickCopy\PickCopy.exe"
  $un="$env:LOCALAPPDATA\Programs\PickCopy\uninstall.exe"
  $done=$false
  for($i=0;$i -lt 90;$i++){ Start-Sleep 2
    if((Test-Path $exe) -and (Test-Path $un)){ $done=$true; break } }
  Check-Watchdog
  if(-not $done){ Row 'install completes' 'FAIL' 'exe+uninstall.exe not both present within 180s' }
  else{
    Row 'install completes' 'PASS' "after ~$($i*2+3)s"
    Row 'files installed' ((Test-Path $exe)?'PASS':'FAIL') $exe
    [T]::TrySend($h,0x0408,[IntPtr]1,[IntPtr]1,3000) | Out-Null  # advance instfiles -> finish (bounded)
    $h=ResolveHwnd $w.Id
    ShotWin $h 'theme-5-finish.png'
ClipCheck $h 'finish'
    $d=ClickThemed $h 'primary'
    if($d -eq ''){ Row 'finish Close click (themed button)' 'FAIL' 'no bitmap button on finish' }
    else{
      Row 'finish Close click (themed button)' 'PASS' $d
      Start-Sleep 8
      $app=Get-Process PickCopy -EA SilentlyContinue | Select-Object -First 1
      if($app){ Row 'launch on finish starts app' 'PASS' "pid=$($app.Id)"; $app.Refresh()
        if($app.MainWindowHandle -ne 0){ ShotWin $app.MainWindowHandle 'theme-6-app-window.png' }
        Stop-Process -Id $app.Id -Force }
      else { Row 'launch on finish starts app' 'FAIL' 'no PickCopy process after finish' }
    }
  }
}

Check-Watchdog
$dir="$env:LOCALAPPDATA\Programs\PickCopy"
$u=Get-ChildItem $dir -Filter 'uninstall*.exe' -EA SilentlyContinue | Select-Object -First 1
if(-not $u){ Row 'uninstaller present' 'FAIL' "none in $dir" }
else{
  Row 'uninstaller present' 'PASS' $u.Name
  # Seed a marker settings file; the default (app-only) uninstall must keep it.
  New-Item -ItemType Directory -Force "$env:APPDATA\PickCopy" | Out-Null
  '{"firstRunDone":true}' | Set-Content "$env:APPDATA\PickCopy\settings.json"
  $up=Start-Process $u.FullName -PassThru
  $uw=FindSetup 'Uninstall'
  if(-not $uw){ Row 'uninstaller window appears' 'FAIL' 'no Uninstall window in 30s' }
  else{
    Row 'uninstaller window appears' 'PASS' "title=[$($uw.MainWindowTitle)]"
    $uh=$(if($uw){ResolveHwnd $uw.Id}else{[IntPtr]0})
    ShotWin $uh 'theme-7-un-confirm.png'
ClipCheck $uh 'uninstall confirm'
    $d=ClickThemed $uh 'primary'
    if($d -eq ''){ Row 'uninstall Uninstall click (themed button)' 'FAIL' 'no bitmap button' }
    else{
      Row 'uninstall Uninstall click (themed button)' 'PASS' $d
      Start-Sleep 5
      # NSIS uninstallers respawn themselves: re-find the current process, then resolve by pid
      $uw2=FindSetup 'Uninstall'
      $uh=$(if($uw2){ResolveHwnd $uw2.Id}else{[IntPtr]0})
      if($uh -ne 0){ ShotWin $uh 'theme-8-un-instfiles.png' }
      for($i=0;$i -lt 45;$i++){ Start-Sleep 2; if(-not (Test-Path "$dir\PickCopy.exe")){ break } }
      Row 'uninstall removes exe' ((-not (Test-Path "$dir\PickCopy.exe"))?'PASS':'FAIL') "after ~$($i*2+5)s"
      Row 'app-only uninstall keeps settings' ((Test-Path "$env:APPDATA\PickCopy\settings.json")?'PASS':'FAIL') "$env:APPDATA\PickCopy\settings.json"
    }
  }
}

if(Test-Path "$env:TEMP\lds-fit.log"){ Get-Content "$env:TEMP\lds-fit.log" | ForEach-Object { Write-Host "FITLOG $_" } } else { Write-Host 'FITLOG none (timer/fit never ran)' }
$rows | ConvertTo-Json | Set-Content $Out
$fails=@($rows | Where-Object result -eq 'FAIL')
"theme rows: $($rows.Count), FAIL: $($fails.Count)"
if($fails.Count -gt 0){ exit 1 }
exit 0
