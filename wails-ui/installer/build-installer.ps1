# Build the themed installer from ONE per-app config file - no .nsi hand edits.
#
# Reads app.json (name, version, exe, icon, brand, tagline, chips, credit),
# optionally cross-checks (or imports) the built exe's version info, then calls
# makensis with /D defines. The .nsi only carries !ifndef fallbacks, so the
# command line always wins. An EMPTY optional value (tagline, chip, credit)
# means "omit it" - the theme renders nothing for it.
#
# Usage:
#   pwsh build-installer.ps1                                  # app.json + modern.nsi next to this script
#   pwsh build-installer.ps1 -Config myapp.json -Nsi myapp.nsi
#   pwsh build-installer.ps1 -ExePath ..\bin\PickCopy.exe     # cross-check version vs the exe
#   pwsh build-installer.ps1 -FromExe -ExePath ..\bin\X.exe   # take name/version FROM the exe
param(
  [string]$Config   = "$PSScriptRoot\app.json",
  [string]$Nsi      = "$PSScriptRoot\modern.nsi",
  [string]$Makensis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe",
  [string]$ExePath  = "",
  [switch]$FromExe,
  [string[]]$ExtraDefine = @()   # e.g. 'ARG_WAILS_AMD64_BINARY=..\bin\PickCopy.exe'
)
$ErrorActionPreference = 'Stop'

if(-not (Test-Path $Config)){ throw "config not found: $Config" }
if(-not (Test-Path $Nsi)){ throw "nsi not found: $Nsi" }
if(-not (Test-Path $Makensis)){ throw "makensis not found: $Makensis" }
$cfg = Get-Content $Config -Raw | ConvertFrom-Json

# --- optional: read identity from the built exe's version info ---------------
if($ExePath -ne '' -and (Test-Path $ExePath)){
  $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo((Resolve-Path $ExePath).Path)
  if($FromExe){
    if($vi.ProductName){ $cfg.AppName = $vi.ProductName }
    if($vi.FileVersion){ $cfg.Version4 = $vi.FileVersion }
    if($vi.ProductVersion){ $cfg.Version = $vi.ProductVersion }
    Write-Host "FromExe: name=$($cfg.AppName) version=$($cfg.Version) version4=$($cfg.Version4)"
  } else {
    if($vi.FileVersion -and $vi.FileVersion -ne $cfg.Version4){
      Write-Warning "exe FileVersion ($($vi.FileVersion)) != config Version4 ($($cfg.Version4)) - config wins"
    }
    if($vi.ProductName -and $vi.ProductName -ne $cfg.AppName){
      Write-Warning "exe ProductName ($($vi.ProductName)) != config AppName ($($cfg.AppName)) - config wins"
    }
  }
}

# --- validation ---------------------------------------------------------------
foreach($k in 'AppName','AppExe','Company','Copyright','Version','Version4'){
  if(-not $cfg.$k){ throw "app.json missing required field: $k" }
}
if($cfg.Version4 -notmatch '^\d+\.\d+\.\d+\.\d+$'){ throw "Version4 must be strict a.b.c.d, got: $($cfg.Version4)" }
$scope = if($cfg.InstallScope){ $cfg.InstallScope } else { 'user' }
if($scope -notin 'user','admin'){ throw "InstallScope must be 'user' or 'admin', got: $scope" }
$icon = if($cfg.Icon){ $cfg.Icon } else { 'icon.ico' }
$iconPath = Join-Path (Split-Path $Nsi -Parent) $icon
if(-not (Test-Path $iconPath)){ throw "icon not found next to the .nsi: $icon" }

# --- defines ------------------------------------------------------------------
$defs = @(
  "/DINFO_PROJECTNAME=$($cfg.AppName)",
  "/DINFO_COMPANYNAME=$($cfg.Company)",
  "/DINFO_PRODUCTNAME=$($cfg.AppName)",
  "/DINFO_PRODUCTVERSION=$($cfg.Version)",
  "/DINFO_VERSION4=$($cfg.Version4)",
  "/DINFO_COPYRIGHT=$($cfg.Copyright)",
  "/DPRODUCT_EXECUTABLE=$($cfg.AppExe)",
  "/DWAILS_INSTALL_SCOPE=$scope",
  "/DINFO_ICON=$icon",
  "/DLDS_APP_NAME=$($cfg.AppName)",
  "/DLDS_APP_EXE=$($cfg.AppExe)"
)
# optionals: always passed; empty string = omit from the wizard
$defs += "/DLDS_APP_TAGLINE=$(if($cfg.Tagline){$cfg.Tagline}else{''})"
$defs += "/DLDS_APP_CREDIT=$(if($cfg.Credit){$cfg.Credit}else{''})"
$defs += "/DLDS_BRAND=$(if($cfg.Brand){$cfg.Brand}else{'LAKSHAN DEVSTUDIO'})"
for($i=0;$i -lt 3;$i++){
  $chip = if($cfg.Chips -and $cfg.Chips.Count -gt $i){ $cfg.Chips[$i] } else { '' }
  $defs += "/DLDS_CHIP$($i+1)=$chip"
}

foreach($x in $ExtraDefine){ $defs += "/D$x" }

$argLine = ($defs | ForEach-Object { if($_ -match '\s'){ '"' + $_ + '"' } else { $_ } }) -join ' '
Write-Host "makensis $argLine `"$Nsi`""
# makensis resolves relative paths (theme assets, wails binary) from the CWD:
# compile from the .nsi's own directory.
Push-Location (Split-Path $Nsi -Parent)
try {
  & $Makensis @defs (Split-Path $Nsi -Leaf)
  if($LASTEXITCODE -ne 0){ throw "makensis failed ($LASTEXITCODE)" }
} finally { Pop-Location }
Write-Host 'installer built OK'
