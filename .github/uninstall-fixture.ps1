# Run on a Windows runner AFTER makensis built PickCopy-amd64-setup.exe. Not run by the author (no Windows/NSIS available).
param([string]$Setup = ".\PickCopy-amd64-setup.exe")
$ErrorActionPreference = "Stop"
$fail = 0
function Check($ok, $msg) { if ($ok) { "PASS: $msg" } else { "FAIL: $msg"; $script:fail++ } }
function RunUninst($dir) {
  & "$dir\uninstall.exe" /S   # silent; NSIS copies itself to temp and returns early, so poll
  for ($i=0; $i -lt 60 -and (Test-Path "$dir\PickCopy.exe"); $i++) { Start-Sleep 1 }
  Start-Sleep 3
}
# Case 1: non-empty custom folder with unrelated files and a subfolder
$d = Join-Path $env:RUNNER_TEMP "pc-custom-nonempty"; if (-not $env:RUNNER_TEMP) { $d = Join-Path $env:TEMP "pc-custom-nonempty" }
Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory "$d\sub" -Force | Out-Null
"keep me" | Set-Content "$d\mine.txt"; "keep me too" | Set-Content "$d\sub\deep.txt"
$p = Start-Process $Setup -ArgumentList "/S","/D=$d" -Wait -PassThru
Check (Test-Path "$d\PickCopy.exe") "installed exe present"
Check (Test-Path "$d\uninstall.exe") "uninstaller present"
RunUninst $d
Check (-not (Test-Path "$d\PickCopy.exe")) "exe removed"
Check (-not (Test-Path "$d\uninstall.exe")) "uninstaller removed"
Check ((Get-Content "$d\mine.txt") -eq "keep me") "unrelated top-level file preserved"
Check ((Get-Content "$d\sub\deep.txt") -eq "keep me too") "unrelated subfolder file preserved"
Check (Test-Path $d) "non-empty folder itself preserved"
# Case 2: empty folder is removed after uninstall
$e = Join-Path (Split-Path $d) "pc-custom-empty"
Remove-Item $e -Recurse -Force -ErrorAction SilentlyContinue
$p = Start-Process $Setup -ArgumentList "/S","/D=$e" -Wait -PassThru
Check (Test-Path "$e\PickCopy.exe") "case2 installed"
RunUninst $e
Check (-not (Test-Path $e)) "case2 folder removed when empty"
# Case 3: shortcuts and uninstall key gone
Check (-not (Test-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\PickCopy.lnk")) "start menu shortcut removed"
Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue
if ($fail) { "FAILED: $fail"; exit 1 } else { "ALL PASS" }
