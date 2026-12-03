; ============================================================================
; PickCopy installer on the Lakshan DevStudio modern theme (house standard).
; Same install behaviour as project.nsi (same sections, same wails macros);
; only the UI layer differs. Output keeps a -modern suffix so the proven
; classic installer stays the shipping default until the theme is approved.
; ============================================================================
; --- per-app config ----------------------------------------------------------
; Every value can come from makensis /D (see build-installer.ps1 + app.json);
; these !ifndef blocks are only the fallback defaults for hand builds.
!ifndef INFO_PROJECTNAME
  !define INFO_PROJECTNAME    "PickCopy"
!endif
!ifndef INFO_COMPANYNAME
  !define INFO_COMPANYNAME    "PickCopy"
!endif
!ifndef INFO_PRODUCTNAME
  !define INFO_PRODUCTNAME    "PickCopy"
!endif
!ifndef INFO_PRODUCTVERSION
  !define INFO_PRODUCTVERSION "1.01"
!endif
!ifndef INFO_VERSION4
  !define INFO_VERSION4       "1.1.0.0"   ; strict 4-part for VIProductVersion
!endif
!ifndef INFO_COPYRIGHT
  !define INFO_COPYRIGHT      "PickCopy"
!endif
!ifndef PRODUCT_EXECUTABLE
  !define PRODUCT_EXECUTABLE  "PickCopy.exe"
!endif
!ifndef WAILS_INSTALL_SCOPE
  !define WAILS_INSTALL_SCOPE "user"   # per-user install in %LOCALAPPDATA%\Programs, no UAC prompt
!endif

; --- theme config (per-app) --------------------------------------------------
!ifndef LDS_APP_NAME
  !define LDS_APP_NAME   "PickCopy"
!endif
!ifndef LDS_APP_EXE
  !define LDS_APP_EXE    "PickCopy.exe"
!endif
!ifndef LDS_APP_TAGLINE
  !define LDS_APP_TAGLINE "Copies the original photos your client picked. Nothing is ever overwritten."
!endif
!ifndef LDS_CHIP1
  !define LDS_CHIP1 "Never overwrites"
!endif
!ifndef LDS_CHIP2
  !define LDS_CHIP2 "Preview before copy"
!endif
!ifndef LDS_CHIP3
  !define LDS_CHIP3 "Fully local, no cloud"
!endif
!ifndef LDS_APP_CREDIT
  !define LDS_APP_CREDIT "Inspired by Sanjay Kumar Swami's Studio Helper Software"
!endif

Unicode true

!include "wails_tools.nsh"

VIProductVersion "${INFO_VERSION4}"
VIFileVersion    "${INFO_VERSION4}"
VIAddVersionKey "CompanyName"     "${INFO_COMPANYNAME}"
VIAddVersionKey "FileDescription" "${INFO_PRODUCTNAME} Installer"
VIAddVersionKey "ProductVersion"  "${INFO_PRODUCTVERSION}"
VIAddVersionKey "FileVersion"     "${INFO_PRODUCTVERSION}"
VIAddVersionKey "LegalCopyright"  "${INFO_COPYRIGHT}"
VIAddVersionKey "ProductName"     "${INFO_PRODUCTNAME}"

ManifestDPIAware true

!ifndef INFO_ICON
  !define INFO_ICON "icon.ico"
!endif
!if /FileExists "${INFO_ICON}"
  Icon "${INFO_ICON}"
  UninstallIcon "${INFO_ICON}"
!endif

!include "theme\ModernLDS.nsh"

BrandingText " "
ShowInstDetails show

Name "${INFO_PRODUCTNAME}"
OutFile "${INFO_PROJECTNAME}-${ARCH}-setup-modern.exe"
!if "${WAILS_INSTALL_SCOPE}" == "user"
    InstallDir "$LOCALAPPDATA\Programs\${INFO_PRODUCTNAME}"
!else
    InstallDir "$PROGRAMFILES64\${INFO_COMPANYNAME}\${INFO_PRODUCTNAME}"
!endif

Page custom lds.welcome
Page custom lds.dir
Page instfiles lds.instshow
Page custom lds.finish

UninstPage custom un.ldsConfirm
UninstPage instfiles un.ldsInstShow

Function .onInit
   !insertmacro wails.checkArchitecture
   InitPluginsDir
   !insertmacro LDS_EXTRACT_ASSETS
   !insertmacro LDS_MAKEFONTS
FunctionEnd

Function un.onInit
   ; the uninstaller is a separate exe: it needs its own assets and fonts
   InitPluginsDir
   !insertmacro LDS_EXTRACT_ASSETS
   !insertmacro LDS_MAKEFONTS
FunctionEnd

Function .onGUIInit
   !insertmacro LDS_OUTER_STYLE
FunctionEnd

Function un.onGUIInit
   !insertmacro LDS_OUTER_STYLE
FunctionEnd

Section
    !insertmacro wails.setShellContext

    !insertmacro wails.webview2runtime

    SetOutPath $INSTDIR

    !insertmacro wails.files

    CreateDirectory "$SMPROGRAMS\${INFO_PRODUCTNAME}"
    CreateShortcut "$SMPROGRAMS\${INFO_PRODUCTNAME}\${INFO_PRODUCTNAME}.lnk" "$INSTDIR\${PRODUCT_EXECUTABLE}"
    CreateShortcut "$SMPROGRAMS\${INFO_PRODUCTNAME}\Uninstall ${INFO_PRODUCTNAME}.lnk" "$INSTDIR\uninstall.exe" "" "$INSTDIR\uninstall.exe" 0
    CreateShortCut "$DESKTOP\${INFO_PRODUCTNAME}.lnk" "$INSTDIR\${PRODUCT_EXECUTABLE}"

    !insertmacro wails.associateFiles

    !insertmacro wails.writeUninstaller
SectionEnd

Section "uninstall"
    !insertmacro wails.setShellContext

    RMDir /r "$AppData\${PRODUCT_EXECUTABLE}" # Remove the WebView2 DataPath

    # Remove only files this installer put there. Never recurse into $INSTDIR:
    # the user may have picked an existing folder with unrelated files.
    Delete "$INSTDIR\${PRODUCT_EXECUTABLE}"

    Delete "$SMPROGRAMS\${INFO_PRODUCTNAME}\${INFO_PRODUCTNAME}.lnk"
    Delete "$SMPROGRAMS\${INFO_PRODUCTNAME}\Uninstall ${INFO_PRODUCTNAME}.lnk"
    RMDir "$SMPROGRAMS\${INFO_PRODUCTNAME}"
    Delete "$DESKTOP\${INFO_PRODUCTNAME}.lnk"

    !insertmacro wails.unassociateFiles

    !insertmacro wails.deleteUninstaller

    # Non-recursive: removes the folder only if now empty, else leaves it and the user's files.
    RMDir "$INSTDIR"

    # Remove-complete choice from the themed confirm page (default: app-only,
    # settings and logs stay). Only runs when the user ticked the box.
    ${If} $LDS.UnAll == 1
        RMDir /r "$APPDATA\${INFO_PRODUCTNAME}"          ; settings.json and app config
        RMDir /r "$DOCUMENTS\${INFO_PRODUCTNAME}\Logs"   ; local logs
        RMDir "$DOCUMENTS\${INFO_PRODUCTNAME}"           ; removes only if now empty
    ${EndIf}
SectionEnd
