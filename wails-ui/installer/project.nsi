## PickCopy installer: PREPARATION ONLY (not built, not run, not tested).
## Derived from the Wails v3.1.0 NSIS template (MIT). No password page. No company name is invented.
## Build (on Windows with NSIS installed), from this folder, after `wails3 generate webview2bootstrapper -dir .`:
##   makensis -DARG_WAILS_AMD64_BINARY=..\PickCopy.exe project.nsi
!define INFO_PROJECTNAME    "PickCopy"
!define INFO_COMPANYNAME    "PickCopy"
!define INFO_PRODUCTNAME    "PickCopy"
!define INFO_PRODUCTVERSION "1.0.0"
!define INFO_COPYRIGHT      "PickCopy"
!define PRODUCT_EXECUTABLE  "PickCopy.exe"
!define WAILS_INSTALL_SCOPE "user"   # proposal: per-user install in %LOCALAPPDATA%\Programs, no UAC prompt
## SUPPORTED_BY: the user's exact credit/support wording is NOT decided. Leave undefined until given:
## !define SUPPORTED_BY "..."
Unicode true

####
## Please note: Template replacements don't work in this file. They are provided with default defines like
## mentioned underneath.
## If the keyword is not defined, "wails_tools.nsh" will populate them.
## If they are defined here, "wails_tools.nsh" will not touch them. This allows you to use this project.nsi manually
## from outside of Wails for debugging and development of the installer.
## 
## For development first make a wails nsis build to populate the "wails_tools.nsh":
## > wails build --target windows/amd64 --nsis
## Then you can call makensis on this file with specifying the path to your binary:
## For a AMD64 only installer:
## > makensis -DARG_WAILS_AMD64_BINARY=..\..\bin\app.exe
## For a ARM64 only installer:
## > makensis -DARG_WAILS_ARM64_BINARY=..\..\bin\app.exe
## For a installer with both architectures:
## > makensis -DARG_WAILS_AMD64_BINARY=..\..\bin\app-amd64.exe -DARG_WAILS_ARM64_BINARY=..\..\bin\app-arm64.exe
####
## The following information is taken from the wails_tools.nsh file, but they can be overwritten here.
####
## !define INFO_PROJECTNAME    "my-project" # Default "{{.Name}}"
## !define INFO_COMPANYNAME    "My Company" # Default "{{.ProductCompany}}"
## !define INFO_PRODUCTNAME    "My Product Name" # Default "{{.ProductName}}"
## !define INFO_PRODUCTVERSION "1.0.0"     # Default "{{.ProductVersion}}"
## !define INFO_COPYRIGHT      "(c) Now, My Company" # Default "{{.ProductCopyright}}"
###
## !define PRODUCT_EXECUTABLE  "Application.exe"      # Default "${INFO_PROJECTNAME}.exe"
## !define UNINST_KEY_NAME     "UninstKeyInRegistry"  # Default "${INFO_COMPANYNAME}${INFO_PRODUCTNAME}"
####
## !define REQUEST_EXECUTION_LEVEL "admin"            # Default "admin"  see also https://nsis.sourceforge.io/Docs/Chapter4.html
## !define WAILS_INSTALL_SCOPE     "user"             # Default "machine" - set to "user" for per-user install ($LOCALAPPDATA) without UAC prompt
####
## Include the wails tools
####
!include "wails_tools.nsh"

# The version information for this two must consist of 4 parts
VIProductVersion "${INFO_PRODUCTVERSION}.0"
VIFileVersion    "${INFO_PRODUCTVERSION}.0"

VIAddVersionKey "CompanyName"     "${INFO_COMPANYNAME}"
VIAddVersionKey "FileDescription" "${INFO_PRODUCTNAME} Installer"
VIAddVersionKey "ProductVersion"  "${INFO_PRODUCTVERSION}"
VIAddVersionKey "FileVersion"     "${INFO_PRODUCTVERSION}"
VIAddVersionKey "LegalCopyright"  "${INFO_COPYRIGHT}"
VIAddVersionKey "ProductName"     "${INFO_PRODUCTNAME}"

# Enable HiDPI support. https://nsis.sourceforge.io/Reference/ManifestDPIAware
ManifestDPIAware true

!include "MUI.nsh"

!if /FileExists "icon.ico"
  !define MUI_ICON "icon.ico"
  !define MUI_UNICON "icon.ico"
!endif
!ifdef SUPPORTED_BY
  !define MUI_WELCOMEPAGE_TEXT "Setup will install ${INFO_PRODUCTNAME}. ${SUPPORTED_BY}."
  !define MUI_FINISHPAGE_TEXT "${INFO_PRODUCTNAME} is installed. ${SUPPORTED_BY}."
!endif
# !define MUI_WELCOMEFINISHPAGE_BITMAP "resources\leftimage.bmp" #Include this to add a bitmap on the left side of the Welcome Page. Must be a size of 164x314
!define MUI_FINISHPAGE_NOAUTOCLOSE # Wait on the INSTFILES page so the user can take a look into the details of the installation steps
!define MUI_ABORTWARNING # This will warn the user if they exit from the installer.

!insertmacro MUI_PAGE_WELCOME # Welcome to the installer page.
# !insertmacro MUI_PAGE_LICENSE "resources\eula.txt" # Adds a EULA page to the installer
!insertmacro MUI_PAGE_DIRECTORY # In which folder install page.
!insertmacro MUI_PAGE_INSTFILES # Installing page.
!insertmacro MUI_PAGE_FINISH # Finished installation page.

!insertmacro MUI_UNPAGE_INSTFILES # Uninstalling page

!insertmacro MUI_LANGUAGE "English" # Set the Language of the installer

## The following two statements can be used to sign the installer and the uninstaller. The path to the binaries are provided in %1
#!uninstfinalize 'signtool --file "%1"'
#!finalize 'signtool --file "%1"'

Name "${INFO_PRODUCTNAME}"
OutFile "${INFO_PROJECTNAME}-${ARCH}-setup.exe" # Name of the installer's file.
!if "${WAILS_INSTALL_SCOPE}" == "user"
    InstallDir "$LOCALAPPDATA\Programs\${INFO_PRODUCTNAME}"
!else
    InstallDir "$PROGRAMFILES64\${INFO_COMPANYNAME}\${INFO_PRODUCTNAME}"
!endif
ShowInstDetails show # This will always show the installation details.

Function .onInit
   !insertmacro wails.checkArchitecture
FunctionEnd

Section
    !insertmacro wails.setShellContext

    !insertmacro wails.webview2runtime

    SetOutPath $INSTDIR
    
    !insertmacro wails.files
    File "/oname=PickCopy.ico" "icon.ico"

    CreateShortcut "$SMPROGRAMS\${INFO_PRODUCTNAME}.lnk" "$INSTDIR\${PRODUCT_EXECUTABLE}" "" "$INSTDIR\PickCopy.ico" 0
    CreateShortCut "$DESKTOP\${INFO_PRODUCTNAME}.lnk" "$INSTDIR\${PRODUCT_EXECUTABLE}" "" "$INSTDIR\PickCopy.ico" 0

    !insertmacro wails.associateFiles
    
    !insertmacro wails.writeUninstaller
    WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\PickCopy.ico"
SectionEnd

Section "uninstall" 
    !insertmacro wails.setShellContext

    RMDir /r "$AppData\${PRODUCT_EXECUTABLE}" # Remove the WebView2 DataPath

    # Remove only files this installer put there. Never recurse into $INSTDIR:
    # the user may have picked an existing folder with unrelated files.
    Delete "$INSTDIR\${PRODUCT_EXECUTABLE}"
    Delete "$INSTDIR\PickCopy.ico"

    Delete "$SMPROGRAMS\${INFO_PRODUCTNAME}.lnk"
    Delete "$DESKTOP\${INFO_PRODUCTNAME}.lnk"

    !insertmacro wails.unassociateFiles

    !insertmacro wails.deleteUninstaller

    # Non-recursive: removes the folder only if now empty, else leaves it and the user's files.
    RMDir "$INSTDIR"
SectionEnd
