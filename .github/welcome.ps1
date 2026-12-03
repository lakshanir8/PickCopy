# First-run Welcome observation on a clean profile (closes the r12 INCONCLUSIVE gap).
# PASS/FAIL per check; a screenshot is taken at each stage. Not a release step.
param([string]$Exe,[string]$Out,[string]$Dir)
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$R=@(); function Add($n,$s,$d){ $script:R+=[pscustomobject]@{check=$n;result=$s;detail=$d}; "$s $n $d" }
function Shot($name){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object Drawing.Bitmap $b.Width,$b.Height; [Drawing.Graphics]::FromImage($bmp).CopyFromScreen($b.Location,[Drawing.Point]::Empty,$b.Size); $bmp.Save((Join-Path $Dir $name)); $bmp.Dispose() }
# Force a clean profile: no settings and no log folder from any earlier step.
Remove-Item "$env:APPDATA\PickCopy" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item "$env:USERPROFILE\Documents\PickCopy" -Recurse -Force -ErrorAction SilentlyContinue
$cleanA = -not (Test-Path "$env:APPDATA\PickCopy"); $cleanB = -not (Test-Path "$env:USERPROFILE\Documents\PickCopy")
Add 'profile clean before first launch' $(if($cleanA -and $cleanB){'PASS'}else{'FAIL'}) ("appdata_removed=$cleanA docs_removed=$cleanB")
$AE=[System.Windows.Automation.AutomationElement]; $root=$AE::RootElement
function FindBtn($win,$name,$secs=15){ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  for($i=0;$i -lt $secs;$i++){ $e=$win.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function FindAny($win,$name,$secs=15){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)
  for($i=0;$i -lt $secs;$i++){ $e=$win.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function WaitWin($pid_,$secs=40){ $w=$null; for($i=0;$i -lt $secs -and -not $w;$i++){ Start-Sleep 1; $w=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$pid_))) }; return $w }
# --- First launch: Welcome must appear ---
$p=Start-Process $Exe -PassThru
$win=WaitWin $p.Id 60
if(-not $win){ Add 'first launch: window found' 'FAIL' 'no top-level window in 60s'; ConvertTo-Json -InputObject @($R) | Set-Content $Out; Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; exit 1 }
Add 'first launch: window found' 'PASS' ("title=[{0}]" -f $win.Current.Name)
Start-Sleep 3
Shot 'welcome-1-first-launch.png'
$skip=FindBtn $win 'Skip for now' 15
$start=FindBtn $win 'Start PickCopy' 5
$title=FindAny $win 'Welcome to PickCopy' 5
Add 'first-run Welcome dialog shown' $(if($skip -and $start -and $title){'PASS'}else{'FAIL'}) ("skip_button=$([bool]$skip) start_button=$([bool]$start) title_text=$([bool]$title)")
if(-not $skip){ Shot 'welcome-1b-no-skip.png'; ConvertTo-Json -InputObject @($R) | Set-Content $Out; Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; exit 1 }
# --- Skip path: dialog closes, main window usable, settings persisted ---
try{ ($skip.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)).Invoke(); Start-Sleep 3; Add 'Skip for now clicked' 'PASS' '' }catch{ Add 'Skip for now clicked' 'FAIL' $_.Exception.Message }
Shot 'welcome-2-after-skip.png'
$stillThere=$false; try{ $stillThere=[bool]($win.FindFirst('Descendants',(New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'Skip for now')),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))))) }catch{}
Add 'Welcome dialog closed after Skip' $(if(-not $stillThere){'PASS'}else{'FAIL'}) ''
$pv=FindBtn $win 'Preview' 10
Add 'main window usable after Skip (Preview present)' $(if($pv){'PASS'}else{'FAIL'}) ("enabled=$($pv.Current.IsEnabled -eq $true)")
$cfg="$env:APPDATA\PickCopy\settings.json"; $saved=$false; $done=$false
for($i=0;$i -lt 10 -and -not $saved;$i++){ if(Test-Path $cfg){ $saved=$true; break }; Start-Sleep 1 }
if($saved){ try{ $j=Get-Content $cfg -Raw | ConvertFrom-Json; $done=($j.firstRunDone -eq $true) }catch{ $done=($null -ne (Select-String -Path $cfg -Pattern 'firstRunDone' -Quiet)) } }
Add 'Skip persisted firstRunDone in settings.json' $(if($saved -and $done){'PASS'}else{'FAIL'}) ("settings_file=$saved firstRunDone=$done")
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 2
# --- Second launch: Welcome must NOT appear again ---
$p2=Start-Process $Exe -PassThru
$win2=WaitWin $p2.Id 60
if(-not $win2){ Add 'second launch: window found' 'FAIL' 'no top-level window in 60s' } else {
  Add 'second launch: window found' 'PASS' ("title=[{0}]" -f $win2.Current.Name)
  Start-Sleep 4; Shot 'welcome-3-second-launch.png'
  $again=FindBtn $win2 'Skip for now' 8
  Add 'Welcome suppressed on second run' $(if(-not $again){'PASS'}else{'FAIL'}) ("skip_button_found_again=$([bool]$again)")
  $pv2=FindBtn $win2 'Preview' 8
  Add 'second run reaches main window (Preview present)' $(if($pv2){'PASS'}else{'FAIL'}) ''
}
Stop-Process -Id $p2.Id -Force -ErrorAction SilentlyContinue
ConvertTo-Json -InputObject @($R) | Set-Content $Out
if(@($R | Where-Object result -eq 'FAIL').Count -gt 0){ exit 1 }
