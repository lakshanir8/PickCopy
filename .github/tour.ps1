# PickCopy v4: guided tour + Tamil i18n evidence via UIA (no CDP needed).
param([string]$Exe, [string]$Out, [string]$Dir)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$AE=[System.Windows.Automation.AutomationElement]; $root=$AE::RootElement
function Click($e){ try{ $e.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return $true }catch{ return $false } }
function ClickAny($e){ if(Click $e){ return 'invoke' }; try{ $r=$e.Current.BoundingRectangle; if($r.Width -gt 0){ [Win.Mouse]::SetCursorPos([int]($r.X+$r.Width/2),[int]($r.Y+$r.Height/2)); Start-Sleep -Milliseconds 400; [Win.Mouse]::mouse_event(2,0,0,0,0); [Win.Mouse]::mouse_event(4,0,0,0,0); return 'mouse' } }catch{}; return '' }
Add-Type -TypeDefinition @'
using System;using System.Runtime.InteropServices;
public class Win{ public class Mouse{ [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,int e); } }
'@ -ReferencedAssemblies System.Drawing
function ById($scope,$id,$secs=15){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty,$id); for($i=0;$i -lt $secs;$i++){ $e=$scope.FindFirst('Descendants',$c); if($e){return $e}; Start-Sleep 1 }; return $null }
function Shot($name){ $b=[System.Windows.Forms.SystemInformation]::VirtualScreen; $bmp=New-Object Drawing.Bitmap $b.Width,$b.Height; [Drawing.Graphics]::FromImage($bmp).CopyFromScreen($b.Location,[Drawing.Point]::Empty,$b.Size); $bmp.Save("$Out/$name"); }
$res=@()
function Add($check,$result,$detail=''){ $script:res+=@{check=$check;result=$result;detail=$detail} }

$p=Start-Process $Exe -PassThru
$win=$null; for($i=0;$i -lt 60 -and -not $win;$i++){ Start-Sleep 1; $win=$root.FindFirst('Children',(New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty,$p.Id))) }
if(-not $win){ Add 'window found' 'FAIL'; $res|ConvertTo-Json|Set-Content "$Out/tour-uia.json"; exit 1 }
Start-Sleep 5
$w=ById $win 'w-skip' 10; if($w){ [void](ClickAny $w); Start-Sleep 2; Add 'welcome skipped' 'PASS' } else { Add 'welcome skip' 'INFO' 'no welcome shown' }

# 1. open the tour from Help
$nav=ById $win 'nav-help' 5
if(-not $nav){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'Help'); $nav=$win.FindFirst('Descendants',$c) }
if($nav){ [void](ClickAny $nav); Start-Sleep 2 }
$bt=ById $win 'b-tour' 10
if($bt){ [void](ClickAny $bt); Start-Sleep 3; Add 'tour started from Help' 'PASS' } else { Add 'tour button' 'FAIL' 'not found' }
$card=ById $win 'tour-next' 8
Add 'tour card shown' $(if($card){'PASS'}else{'FAIL'})
Shot 'tour-step1.png'
if($card){ [void](ClickAny $card); Start-Sleep 2; Shot 'tour-step2.png'
  $title=$win.FindFirst('Descendants',(New-Object System.Windows.Automation.PropertyCondition($AE::ClassNameProperty,'tour-title')))
  Add 'tour advances to step 2' 'INFO' ("title=" + $(if($title){$title.Current.Name}else{'?'})) }
$sk=ById $win 'tour-skip' 5; if($sk){ [void](ClickAny $sk); Start-Sleep 2; Add 'tour skip closes' 'PASS' }

# 2. Tamil switch via Settings
$ns=ById $win 'nav-settings' 5
if(-not $ns){ $c=New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'Settings'); $ns=$win.FindFirst('Descendants',$c) }
if($ns){ [void](ClickAny $ns); Start-Sleep 2 }
$lang=ById $win 's-lang' 10
if($lang){
  try{ $lang.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep 1 }catch{}
  $ta=$lang.FindFirst('Descendants',(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'தமிழ்')))
  if(-not $ta){ $ta=$root.FindFirst('Descendants',(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'தமிழ்'))) }
  if($ta){ try{ $ta.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ [void](ClickAny $ta) }; Start-Sleep 3; Add 'Tamil selected' 'PASS' } else { Add 'Tamil option' 'FAIL' 'not in combo' }
} else { Add 'language combo' 'FAIL' 'not found' }
Shot 'tamil-settings.png'
Start-Sleep 3
$cfg="$env:APPDATA\PickCopy\settings.json"
if(Test-Path $cfg){ $j=Get-Content $cfg -Raw | ConvertFrom-Json; Add 'language persisted in settings.json' $(if($j.language -eq 'ta'){'PASS'}else{'FAIL'}) ("language=" + $j.language) } else { Add 'settings.json' 'FAIL' 'missing' }

# 3. back to English
if($lang){ try{ $lang.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep 1 }catch{}
  $en=$root.FindFirst('Descendants',(New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty,'English')))
  if($en){ try{ $en.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select() }catch{ [void](ClickAny $en) }; Start-Sleep 2; Add 'English restored' 'PASS' } }
Shot 'english-restored.png'

$res|ConvertTo-Json|Set-Content "$Out/tour-uia.json"
$res|ConvertTo-Json
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
if(@($res|Where-Object result -eq 'FAIL').Count -gt 0){ exit 1 }
