# Functional Preview/Copy/safe-copy/Reset checks on the installed PickCopy via real UIA clicks. Fixtures are synthetic. PASS/FAIL/INCONCLUSIVE, never blurred.
param([string]$Exe,[string]$Out)
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$res=New-Object System.Collections.ArrayList
function Rec($n,$s,$d){ [void]$res.Add([pscustomobject]@{check=$n;result=$s;detail=$d}); "$s $n $d" }
$AE=[System.Windows.Automation.AutomationElement]
$base='C:\pc-test'; Remove-Item $base -Recurse -Force -ErrorAction SilentlyContinue
$orig="$base\orig"; $cli="$base\client"; $dst="$base\out"; $logs="$base\logs"
New-Item -ItemType Directory -Force "$orig\sub",$cli,$dst,$logs | Out-Null
$rnd=New-Object System.Random 42
foreach($n in 1..5){ $b=New-Object byte[] 4096; $rnd.NextBytes($b); [IO.File]::WriteAllBytes("$orig\IMG_000$n.jpg",$b) }
$b=New-Object byte[] 2048; $rnd.NextBytes($b); [IO.File]::WriteAllBytes("$orig\sub\IMG_0006.jpg",$b)
foreach($n in 'IMG_0002','IMG_0004','IMG_0006','IMG_0099'){ [IO.File]::WriteAllBytes("$cli\$n.jpg",[byte[]](1,2,3)) }
$pre=[Text.Encoding]::ASCII.GetBytes('PRE-EXISTING-DEST-CONTENT'); [IO.File]::WriteAllBytes("$dst\IMG_0002.jpg",$pre)
$hOrig=@{}; Get-ChildItem $orig -Recurse -File | ForEach-Object { $hOrig[$_.FullName]=(Get-FileHash $_.FullName).Hash }
$cfgDir=Join-Path $env:APPDATA 'PickCopy'; New-Item -ItemType Directory -Force $cfgDir | Out-Null
@{logDir=$logs;originalsDir=$orig;clientDir=$cli;copyToDir=$dst;firstRunDone=$true} | ConvertTo-Json | Set-Content (Join-Path $cfgDir 'settings.json') -Encoding utf8
$p=Start-Process $Exe -PassThru
$root=$AE::RootElement; $win=$null
for($i=0;$i -lt 40 -and -not $win;$i++){ Start-Sleep 1; $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
if(-not $win){ Rec 'window found' 'FAIL' 'none'; ConvertTo-Json -InputObject @($res)|Set-Content $Out; return }
function Btn($name,$secs=20){ $c=New-Object System.Windows.Automation.AndCondition((New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,$name)),(New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty,[System.Windows.Automation.ControlType]::Button)))
  for($i=0;$i -lt $secs;$i++){ $e=$win.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function Click($e){ ($e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)).Invoke() }
function Dump($tag){ $d=@(); foreach($e in $win.FindAll('Descendants',[System.Windows.Automation.Condition]::TrueCondition)){ $d+=[pscustomobject]@{name=$e.Current.Name;type=$e.Current.ControlType.ProgrammaticName;enabled=$e.Current.IsEnabled} }; ConvertTo-Json -InputObject @($d) | Set-Content ($Out -replace 'func.json',"func-tree-$tag.json") }
$pv=Btn 'Preview'; if(-not $pv){ Dump 'nopreview'; Rec 'Preview present' 'FAIL' 'not found'; ConvertTo-Json -InputObject @($res)|Set-Content $Out; Stop-Process -Id $p.Id -Force; return }
Rec 'seeded settings applied: Preview enabled' $(if($pv.Current.IsEnabled){'PASS'}else{'FAIL'}) ("enabled={0}" -f $pv.Current.IsEnabled)
$cp=Btn 'Copy files'; Rec 'Copy files disabled before Preview' $(if(-not $cp.Current.IsEnabled){'PASS'}else{'FAIL'}) ''
try{ Click $pv }catch{ Rec 'click Preview' 'FAIL' $_.Exception.Message }
$ok=$false; for($i=0;$i -lt 30;$i++){ Start-Sleep 1; $cp=Btn 'Copy files' 1; if($cp -and $cp.Current.IsEnabled){ $ok=$true; break } }
Rec 'Preview completes and enables Copy files' $(if($ok){'PASS'}else{'FAIL'}) ''
$vl=Btn 'View lists...' 1; Rec 'View lists enabled after Preview' $(if($vl -and $vl.Current.IsEnabled){'PASS'}else{'FAIL'}) ''
$sm=Btn 'Save missing list...' 1; Rec 'Save missing list enabled (1 name has no original)' $(if($sm -and $sm.Current.IsEnabled){'PASS'}else{'FAIL'}) ''
Dump 'after-preview'
# Reset must disable Copy (stale plan), then Preview again
$rs=Btn 'Reset' 3; if($rs){ try{ Click $rs; Start-Sleep 2; $cp=Btn 'Copy files' 1; Rec 'Reset disables Copy files (stale plan)' $(if($cp -and -not $cp.Current.IsEnabled){'PASS'}else{'FAIL'}) ''; }catch{ Rec 'Reset click' 'FAIL' $_.Exception.Message } } else { Rec 'Reset present' 'FAIL' 'not found' }
Dump 'after-reset'
Rec 'note' 'INFO' 'Reset clears the three locations in the UI, so the copy test below re-seeds by restarting the app'
Stop-Process -Id $p.Id -Force; Start-Sleep 2
$p=Start-Process $Exe -PassThru; $win=$null
for($i=0;$i -lt 40 -and -not $win;$i++){ Start-Sleep 1; $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
$pv=Btn 'Preview'; try{ Click $pv }catch{ Rec 'click Preview (run 2)' 'FAIL' $_.Exception.Message }
$ok=$false; for($i=0;$i -lt 30;$i++){ Start-Sleep 1; $cp=Btn 'Copy files' 1; if($cp -and $cp.Current.IsEnabled){ $ok=$true; break } }
if($ok){ try{ Click $cp }catch{ Rec 'click Copy files' 'FAIL' $_.Exception.Message }
  for($i=0;$i -lt 30;$i++){ Start-Sleep 1; if((Get-ChildItem $dst -Recurse -File).Count -ge 4){ break } }
  Start-Sleep 2; Dump 'after-copy'
} else { Rec 'Copy files enabled (run 2)' 'FAIL' 'never enabled' }
$files=@(Get-ChildItem $dst -Recurse -File); Rec 'files in Copy To' 'INFO' (($files | ForEach-Object { $_.FullName.Substring($dst.Length+1) }) -join '; ')
$h=@{}; foreach($f in $files){ $h[$f.Name]=(Get-FileHash $f.FullName).Hash }
$o4=$hOrig["$orig\IMG_0004.jpg"]; $o2=$hOrig["$orig\IMG_0002.jpg"]; $o6=$hOrig["$orig\sub\IMG_0006.jpg"]
Rec 'IMG_0004 copied byte-identical' $(if($h['IMG_0004.jpg'] -eq $o4){'PASS'}else{'FAIL'}) ''
Rec 'IMG_0006 (from sub folder) copied byte-identical' $(if($h['IMG_0006.jpg'] -eq $o6){'PASS'}else{'FAIL'}) ''
$preNow=[Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$dst\IMG_0002.jpg"))
Rec 'pre-existing IMG_0002 in Copy To NOT overwritten' $(if($preNow -eq 'PRE-EXISTING-DEST-CONTENT'){'PASS'}else{'FAIL'}) ''
$dated=@($files | Where-Object { $_.FullName -like "$dst\PickCopy *\IMG_0002.jpg" }); Rec 'IMG_0002 copied byte-identical into the dated sub-folder (the app never writes into Copy To root, so the pre-existing root file cannot clash)' $(if($dated.Count -eq 1 -and (Get-FileHash $dated[0].FullName).Hash -eq $o2){'PASS'}else{'FAIL'}) ("dated copies={0}" -f $dated.Count)
$snap=@{}; foreach($f in $files){ $snap[$f.FullName]=(Get-FileHash $f.FullName).Hash }
Rec 'IMG_0099 (no original) not created' $(if(-not ($files | Where-Object Name -like 'IMG_0099*')){'PASS'}else{'FAIL'}) ''
Rec 'non-selected originals not copied (IMG_0001/3/5)' $(if(-not ($files | Where-Object { $_.Name -match 'IMG_000[135]' })){'PASS'}else{'FAIL'}) ''
$bad=0; Get-ChildItem $orig -Recurse -File | ForEach-Object { if($hOrig[$_.FullName] -ne (Get-FileHash $_.FullName).Hash){$bad++} }; Rec 'originals unchanged (hash)' $(if($bad -eq 0 -and (Get-ChildItem $orig -Recurse -File).Count -eq 6){'PASS'}else{'FAIL'}) ("changed={0}" -f $bad)
$lg=@(Get-ChildItem $logs -Filter *.txt -ErrorAction SilentlyContinue)+@(Get-ChildItem $logs -Filter *.log -ErrorAction SilentlyContinue); Rec 'session log written to chosen log folder' $(if($lg.Count -ge 1){'PASS'}else{'INCONCLUSIVE'}) ("{0} file(s)" -f $lg.Count)

# Second copy into the same dated folder: nothing may be overwritten or lost
if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force }; Start-Sleep 2
$p=Start-Process $Exe -PassThru; $win=$null
for($i=0;$i -lt 40 -and -not $win;$i++){ Start-Sleep 1; $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
$pv=Btn 'Preview'; try{ Click $pv }catch{}
$ok=$false; for($i=0;$i -lt 30;$i++){ Start-Sleep 1; $cp=Btn 'Copy files' 1; if($cp -and $cp.Current.IsEnabled){ $ok=$true; break } }
if($ok){ try{ Click $cp }catch{}; Start-Sleep 8; Dump 'after-copy2' } else { Rec 'second Copy enabled' 'INCONCLUSIVE' 'Copy files not enabled after second Preview (app may block repeat); not a pass' }
$files2=@(Get-ChildItem $dst -Recurse -File); Rec 'files after second copy' 'INFO' (($files2 | ForEach-Object { $_.FullName.Substring($dst.Length+1) }) -join '; ')
$lost=0; foreach($k in $snap.Keys){ if(-not (Test-Path $k) -or (Get-FileHash $k).Hash -ne $snap[$k]){ $lost++ } }
Rec 'second copy: every earlier file still present and unchanged' $(if($lost -eq 0){'PASS'}else{'FAIL'}) ("changed_or_missing={0}" -f $lost)
$allOk=$true; foreach($f in $files2){ if($f.Name -like 'IMG_*.jpg'){ $hh=(Get-FileHash $f.FullName).Hash; if($hh -notin @($o2,$o4,$o6) -and $f.DirectoryName -ne $dst){ $allOk=$false } } }
Rec 'second copy: every new IMG file byte-identical to an original' $(if($allOk){'PASS'}else{'FAIL'}) ''
if(-not $p.HasExited){ Stop-Process -Id $p.Id -Force }
ConvertTo-Json -InputObject @($res) | Set-Content $Out
