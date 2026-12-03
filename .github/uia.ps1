# Real-control UIA checks for PickCopy v3 (WebView2 exposes the DOM accessibility tree). PASS/FAIL/INCONCLUSIVE per check; INCONCLUSIVE is never PASS.
param([string]$Exe,[string]$Out)
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$R=@(); function Add($n,$s,$d){ $script:R+=[pscustomobject]@{check=$n;result=$s;detail=$d}; "$s $n $d" }
$p=Start-Process $Exe -PassThru
$AE=[System.Windows.Automation.AutomationElement]; $root=$AE::RootElement
$win=$null; for($i=0;$i -lt 40 -and -not $win;$i++){ Start-Sleep 1
  $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
if(-not $win){ Add 'window found' 'FAIL' 'no top-level window for the process in 40s'; ConvertTo-Json -InputObject @($R) | Set-Content $Out; return }
Add 'window found' 'PASS' ("title=[{0}]" -f $win.Current.Name)
Add 'window title' $(if($win.Current.Name -eq 'PickCopy'){'PASS'}else{'FAIL'}) $win.Current.Name
$wr=$win.Current.BoundingRectangle; Add 'window size' 'INFO' ("{0}x{1} at {2},{3}" -f [int]$wr.Width,[int]$wr.Height,[int]$wr.X,[int]$wr.Y)
function Btn($name){ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  for($i=0;$i -lt 25;$i++){ $e=$win.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
$all=$win.FindAll('Descendants',[System.Windows.Automation.Condition]::TrueCondition); Add 'ui tree exposed' $(if($all.Count -gt 10){'PASS'}else{'INCONCLUSIVE'}) ("{0} elements" -f $all.Count)
$dump=@(); foreach($e in $all){ $dump+=[pscustomobject]@{name=$e.Current.Name;type=$e.Current.ControlType.ProgrammaticName;enabled=$e.Current.IsEnabled} }; $dump | ConvertTo-Json | Set-Content ($Out -replace 'uia.json','uia-tree-1.json')
if($all.Count -le 10){ Stop-Process -Id $p.Id -Force; ConvertTo-Json -InputObject @($R) | Set-Content $Out; return }
$wel=Btn 'Skip for now'; if($wel){ Add 'leftover Welcome dismissed' 'INFO' 'welcome.ps1 owns the first-run welcome checks; dismissing here for the UIA pass'; try{ ($wel.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)).Invoke(); Start-Sleep 2 }catch{} }
$all2=$win.FindAll('Descendants',[System.Windows.Automation.Condition]::TrueCondition); $d2=@(); foreach($e in $all2){ $d2+=[pscustomobject]@{name=$e.Current.Name;type=$e.Current.ControlType.ProgrammaticName;enabled=$e.Current.IsEnabled} }; $d2 | ConvertTo-Json | Set-Content ($Out -replace 'uia.json','uia-tree-2.json')
foreach($n in 'File','Settings','Help','About','Preview'){ $b=Btn $n; if($b){ $br=$b.Current.BoundingRectangle; $inside=($br.X -ge $wr.X -and $br.Y -ge $wr.Y -and ($br.X+$br.Width) -le ($wr.X+$wr.Width+2) -and ($br.Y+$br.Height) -le ($wr.Y+$wr.Height+2)); Add "control '$n'" $(if($inside){'PASS'}else{'FAIL'}) ("enabled={0} inside_window={1}" -f $b.Current.IsEnabled,$inside)} else { Add "control '$n'" 'FAIL' 'not found' } }
$pv=Btn 'Preview'; if($pv){ Add 'Preview disabled until three locations are set (by design)' $(if(-not $pv.Current.IsEnabled){'PASS'}else{'FAIL'}) '' }
foreach($n in 'Copy files','Stop','View lists...','Save missing list...'){ $b=Btn $n; if($b){ Add "'$n' disabled before any Preview" $(if(-not $b.Current.IsEnabled){'PASS'}else{'FAIL'}) ("enabled={0}" -f $b.Current.IsEnabled)} else { Add "'$n' present" 'FAIL' 'not found' } }
# Settings view
$s=Btn 'Settings'; if($s){ try{ ($s.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)).Invoke(); Start-Sleep 1; $sv=Btn 'Save'; Add 'Settings view opens (Save button)' $(if($sv){'PASS'}else{'FAIL'}) '' }catch{ Add 'Settings click' 'FAIL' $_.Exception.Message } }
# File menu then Exit
$f=Btn 'File'; if($f){ $opened=$false; foreach($pat in @([System.Windows.Automation.InvokePattern]::Pattern,[System.Windows.Automation.ExpandCollapsePattern]::Pattern)){ try{ $o=$f.GetCurrentPattern($pat); if($pat -eq [System.Windows.Automation.InvokePattern]::Pattern){$o.Invoke()}else{$o.Expand()}; $opened=$true; break }catch{} }
  if(-not $opened){ Add 'File menu opens' 'INCONCLUSIVE' 'no Invoke/ExpandCollapse pattern on File' } else { Start-Sleep 1
    $ex=$win.FindAll('Descendants',(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'Exit'))); Add 'File menu lists Exit' $(if($ex.Count -ge 1){'PASS'}else{'FAIL'}) ("{0} 'Exit' elements" -f $ex.Count) } }
# Exit via the sidebar Exit button (a plain button): must close the app
$xb=Btn 'Exit'; if($xb){ try{ ($xb.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)).Invoke(); $gone=$p.WaitForExit(15000); Add 'Exit closes the app' $(if($gone){'PASS'}else{'FAIL'}) ("exited={0}" -f $gone) }catch{ Add 'Exit invoke' 'FAIL' $_.Exception.Message } } else { Add 'Exit button' 'FAIL' 'not found' }
if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force }
ConvertTo-Json -InputObject @($R) | Set-Content $Out
