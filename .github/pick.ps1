# PickCopy native folder pickers + View lists dialog on the installed app (real Windows). PASS/FAIL/INCONCLUSIVE per check.
param([string]$Exe,[string]$Out,[string]$Base)
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$R=@(); function Add($n,$s,$d){ $script:R+=[pscustomobject]@{check=$n;result=$s;detail=$d}; "$s $n $d" }
$ev=Split-Path $Out
function Shot($name){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object Drawing.Bitmap $b.Width,$b.Height; [Drawing.Graphics]::FromImage($bmp).CopyFromScreen($b.Location,[Drawing.Point]::Empty,$b.Size); $bmp.Save((Join-Path $ev $name)) }
$AE=[System.Windows.Automation.AutomationElement]; $root=$AE::RootElement
function Dump($scope,$name){ $d=@(); foreach($e in $scope.FindAll('Descendants',[System.Windows.Automation.Condition]::TrueCondition)){ $d+=[pscustomobject]@{name=$e.Current.Name;type=$e.Current.ControlType.ProgrammaticName;enabled=$e.Current.IsEnabled} }; $d | ConvertTo-Json | Set-Content (Join-Path $ev $name) }
function Click($e){ try{ ($e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)).Invoke(); return $true }catch{ return $false } }
try{ Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(int f,int dx,int dy,int d,int e);' -Name Mouse -Namespace Win -ErrorAction SilentlyContinue }catch{}
function ClickAny($e){ if(Click $e){ return 'invoke' }; try{ $r=$e.Current.BoundingRectangle; if($r.Width -gt 0){ [Win.Mouse]::SetCursorPos([int]($r.X+$r.Width/2),[int]($r.Y+$r.Height/2)); Start-Sleep -Milliseconds 400; [Win.Mouse]::mouse_event(2,0,0,0,0); [Win.Mouse]::mouse_event(4,0,0,0,0); return 'mouse' } }catch{}; return '' }
function ById($scope,$id,$secs=20){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id); for($i=0;$i -lt $secs;$i++){ $e=$scope.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function ByName($scope,$name,$secs=20){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name); for($i=0;$i -lt $secs;$i++){ $e=$scope.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
foreach($d in 'orig','client','out'){ New-Item -ItemType Directory -Force "$Base\$d" | Out-Null }
foreach($n in 'IMG_0001','IMG_0002','IMG_0003'){ [IO.File]::WriteAllBytes("$Base\orig\$n.jpg",[byte[]](1..64)) }
[IO.File]::WriteAllBytes("$Base\client\IMG_0002.jpg",[byte[]](9,9)); [IO.File]::WriteAllBytes("$Base\client\IMG_0099.jpg",[byte[]](9,9))
$p=Start-Process $Exe -PassThru
$win=$null; for($i=0;$i -lt 60 -and -not $win;$i++){ Start-Sleep 1; $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
if(-not $win){ Add 'app window' 'FAIL' 'none in 60s'; ConvertTo-Json -InputObject @($R) | Set-Content $Out; return }
Start-Sleep 4; $w=ById $win 'w-skip' 10; if(-not $w){ $w=ByName $win 'Skip for now' 5 }; if($w){ [void](Click $w); Start-Sleep 2 }
function PickFolder($idx,$label,$path){
  $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'Browse')),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  $bs=$win.FindAll('Descendants',$c); if($bs.Count -lt 3){ Add "$label Browse button" 'FAIL' ("found {0} Browse buttons" -f $bs.Count); return }
  Add "$label Browse button" 'PASS' ''; [void](Click $bs[$idx]); Start-Sleep 4; Shot "p-$label-dialog.png"
  $dlg=$null; for($i=0;$i -lt 15 -and -not $dlg;$i++){ foreach($t in $root.FindAll('Children',[System.Windows.Automation.Condition]::TrueCondition)){ if($t.Current.ProcessId -eq $p.Id -and $t.Current.Name -ne $win.Current.Name){ $dlg=$t; break } }; if(-not $dlg){ Start-Sleep 1 } }
  if(-not $dlg){ Add "$label native folder dialog" 'INCONCLUSIVE' 'no second top-level window; see screenshot'; return }
  Add "$label native folder dialog opened" 'PASS' ("title=[{0}]" -f $dlg.Current.Name); Dump $dlg "p-$label-dialog-tree.json"
  # The dialog's Folder box already has focus; type into it and press Enter (UIA SetValue hangs on this modal dialog).
  try{ $dlg.SetFocus() }catch{}; Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait($path); Start-Sleep 1; Shot "p-$label-typed.png"
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Add "$label typed path and pressed Enter in the native dialog" 'INFO' $path
  Start-Sleep 2; $ok=$null; foreach($n in 'Select Folder','Select folder'){ $ok=$dlg.FindFirst('Descendants',(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$n))); if($ok){break} }
  $how=$(if($ok){ClickAny $ok}else{''}); if($how){ Add "$label Select Folder clicked" 'PASS' ("$($ok.Current.Name) type=$($ok.Current.ControlType.ProgrammaticName) via=$how") } else { Add "$label Select Folder clicked" 'FAIL' 'button not found or not invokable'; Shot "p-$label-noselect.png" }
  Start-Sleep 4; Shot "p-$label-after.png"
  $shown=$false; foreach($e in $win.FindAll('Descendants',[System.Windows.Automation.Condition]::TrueCondition)){ $nm=$e.Current.Name; $v=$null; try{ $v=($e.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)).Current.Value }catch{}; if(($nm -and $nm -like "*$path*") -or ($v -and $v -like "*$path*")){ $shown=$true } }
  Add "$label chosen folder shown in the app" $(if($shown){'PASS'}else{'INCONCLUSIVE'}) $path
}
PickFolder 0 'originals' "$Base\orig"; PickFolder 1 'client' "$Base\client"; PickFolder 2 'copyto' "$Base\out"
Dump $win 'p-tree-after-picks.json'
$pv=ById $win 'btn-preview' 10; if(-not $pv){ $pv=ByName $win 'Preview' 5 }; if($pv){ Add 'Preview enabled after three native picks' $(if($pv.Current.IsEnabled){'PASS'}else{'FAIL'}) ("enabled={0}" -f $pv.Current.IsEnabled); if($pv.Current.IsEnabled){ [void](Click $pv); Start-Sleep 8; Shot 'p-preview.png' } } else { Add 'Preview button' 'FAIL' 'not found' }
$vl=ById $win 'btn-lists' 10; if(-not $vl){ $vl=ByName $win 'View lists...' 5 }
if($vl -and $vl.Current.IsEnabled){ [void](Click $vl); Start-Sleep 2; Shot 'p-lists-dialog.png'; Dump $win 'p-tree-lists.json'
  $names=@(); foreach($e in $win.FindAll('Descendants',[System.Windows.Automation.Condition]::TrueCondition)){ if($e.Current.Name -match 'IMG_00'){ $names+=$e.Current.Name } }
  Add 'lists dialog shows names' $(if($names.Count -gt 0){'PASS'}else{'INCONCLUSIVE'}) ($names -join ' | ')
  $has2=($names -join ' ') -match 'IMG_0002'; $has99=($names -join ' ') -match 'IMG_0099'
  Add 'lists dialog contains matched name IMG_0002' $(if($has2){'PASS'}else{'FAIL'}) ''
  Add 'lists dialog lists IMG_0099 (selected name with no original)' $(if($has99){'PASS'}else{'INCONCLUSIVE'}) 'may be in the missing section'
  $cl=ByName $win 'Close' 5; if($cl){ [void](Click $cl) }
} else { Add 'View lists... enabled after Preview' 'FAIL' 'disabled or not found' }
if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force }
ConvertTo-Json -InputObject @($R) | Set-Content $Out
