; ============================================================================
; ModernLDS.nsh - Lakshan DevStudio modern installer theme (house standard)
; ----------------------------------------------------------------------------
; A reusable, branded NSIS UI layer. THEME ONLY: it changes how the wizard
; looks and flows, never what gets installed. The app's own .nsi keeps full
; control of sections, files, shortcuts and the uninstaller logic.
; Generic by design: brandmark, title, buttons - no attribution text.
;
; Adopting app defines (all optional except LDS_APP_NAME / LDS_APP_EXE):
;   LDS_APP_NAME      "PickCopy"
;   LDS_APP_EXE       "PickCopy.exe"        (for launch-on-finish)
;   LDS_APP_TAGLINE   one-line description  (default: none)
;   LDS_BRAND         header strip text, drawn at runtime (default "LAKSHAN DEVSTUDIO")
;   LDS_DIR_PAGE      1 = offer Customize > install-folder page (default 1)
;   LDS_LAUNCH        1 = offer launch-on-finish checkbox   (default 1)
;   LDS_COL_BG / LDS_COL_FG / LDS_COL_MUTED / LDS_COL_BLUE
;     theme colours as Win32 COLORREF (0x00BBGGRR)
;
; Required assets (see theme/gen_assets.py): header.bmp (brandmark only),
; btn-install.bmp, btn-customize.bmp, btn-cancel.bmp, btn-back.bmp,
; btn-browse.bmp, btn-close.bmp, btn-uninstall.bmp, check.bmp - baked at 2x,
; matted on BG. Bitmaps are stretched into their controls at runtime
; (NSD_SetStretchedImage), so control size always follows the page geometry.
; ============================================================================
!ifndef LDS_MODERN_NSH
!define LDS_MODERN_NSH

!include nsDialogs.nsh
!include WinMessages.nsh
!include LogicLib.nsh

!ifndef LDS_BRAND
  !define LDS_BRAND "LAKSHAN DEVSTUDIO"
!endif
!ifndef LDS_DIR_PAGE
  !define LDS_DIR_PAGE 1
!endif
!ifndef LDS_LAUNCH
  !define LDS_LAUNCH 1
!endif
!ifndef LDS_COL_BG
  !define LDS_COL_BG    0x00100C0B  ; #0B0C10
!endif
!ifndef LDS_COL_FG
  !define LDS_COL_FG    0x00F5F2F2  ; #F2F2F5
!endif
!ifndef LDS_COL_MUTED
  !define LDS_COL_MUTED 0x00A39A9A  ; #9A9AA3
!endif
!ifndef LDS_COL_BLUE
  !define LDS_COL_BLUE  0x00FF840A  ; #0A84FF
!endif

; page geometry in dialog units (1 DU = 2px at 96dpi)
!define LDS_PW 344        ; inner page width
!define LDS_PH 192        ; inner page height
!define LDS_MX 24         ; side margin
!define LDS_BTN_Y 150     ; button row top
!define LDS_BTN_H 22      ; button height
!define LDS_BTN_W 80      ; primary/secondary button width
!define LDS_BTN_G 60      ; ghost button width
!define LDS_HEAD_H 34     ; header band height

Var LDS.Dialog
Var LDS.FontTitle
Var LDS.FontBase
Var LDS.FontSmall
Var LDS.FontBrand
Var LDS.WantDir
Var LDS.Launch
Var LDS.DirField
Var LDS.Img
Var LDS.UnAll      ; uninstaller: 1 = also remove settings and logs
Var LDS.UnAllCb    ; uninstaller: handle of the remove-all checkbox

; ---------------------------------------------------------------------------
!macro LDS_EXTRACT_ASSETS
  ; The includer calls this from .onInit AFTER InitPluginsDir.
  SetOutPath $PLUGINSDIR
  File "theme\assets\header.bmp"
  File "theme\assets\btn-install.bmp"
  File "theme\assets\btn-customize.bmp"
  File "theme\assets\btn-cancel.bmp"
  File "theme\assets\btn-back.bmp"
  File "theme\assets\btn-browse.bmp"
  File "theme\assets\btn-close.bmp"
  File "theme\assets\btn-uninstall.bmp"
  File "theme\assets\check.bmp"
!macroend

!macro LDS_MAKEFONTS
  ; title ~18pt semibold, base ~9.5pt, small ~9pt
  System::Call 'gdi32::CreateFont(i -24, i 0, i 0, i 0, i 600, i 0, i 0, i 0, i 1, i 0, i 0, i 0, i 0, t "Segoe UI") i .s'
  Pop $LDS.FontTitle
  System::Call 'gdi32::CreateFont(i -13, i 0, i 0, i 0, i 400, i 0, i 0, i 0, i 1, i 0, i 0, i 0, i 0, t "Segoe UI") i .s'
  Pop $LDS.FontBase
  System::Call 'gdi32::CreateFont(i -12, i 0, i 0, i 0, i 400, i 0, i 0, i 0, i 1, i 0, i 0, i 0, i 0, t "Segoe UI") i .s'
  Pop $LDS.FontSmall
  System::Call 'gdi32::CreateFont(i -11, i 0, i 0, i 0, i 600, i 0, i 0, i 0, i 1, i 0, i 0, i 0, i 0, t "Segoe UI") i .s'
  Pop $LDS.FontBrand
!macroend

; Self-calibrating page fit. nsDialogs places controls with ONE px-per-DU
; ratio and MapDialogRect on the freshly-created page can report ANOTHER
; (different base units under DPI virtualisation), which is what clipped the
; Install button off the welcome window's right edge. So: place a 1x1 probe
; label at a known DU position, measure where it actually landed in pixels,
; derive the REAL px-per-DU, and size page/frame/window from that. Falls
; back to MapDialogRect if the probe measurement is nonsense.
!macro LDS_FITPAGE
  ${NSD_CreateLabel} 320u 160u 1u 1u ""
  Pop $R0
  System::Alloc 16
  Pop $R5
  System::Call 'user32::GetWindowRect(i $R0, i $R5)'
  System::Call '*$R5(i .R6, i .R7, i .R8, i .R9)'
  System::Free $R5
  System::Call 'user32::DestroyWindow(i $R0)'
  System::Alloc 16
  Pop $R5
  System::Call 'user32::GetWindowRect(i $LDS.Dialog, i $R5)'
  System::Call '*$R5(i .R0, i .R1, i .R2, i .R3)'
  System::Free $R5
  IntOp $R6 $R6 - $R0   ; probe x offset in px, placed at 320u
  IntOp $R7 $R7 - $R1   ; probe y offset in px, placed at 160u
  ${If} $R6 > 0
  ${AndIf} $R7 > 0
    IntOp $R2 $R6 * 1000
    IntOp $R2 $R2 / 320        ; milli px-per-DU (x)
    IntOp $R3 $R7 * 1000
    IntOp $R3 $R3 / 160        ; milli px-per-DU (y)
    IntOp $R2 $R2 * ${LDS_PW}
    IntOp $R3 $R3 * ${LDS_PH}
    IntOp $R2 $R2 + 500
    IntOp $R3 $R3 + 500
    IntOp $R2 $R2 / 1000       ; R2 = page pxW
    IntOp $R3 $R3 / 1000       ; R3 = page pxH
  ${Else}
    System::Alloc 16
    Pop $R5
    System::Call '*$R5(i 0, i 0, i ${LDS_PW}, i ${LDS_PH})'
    System::Call 'user32::MapDialogRect(i $LDS.Dialog, i $R5)'
    System::Call '*$R5(i 0, i 0, i .R2, i .R3)'
    System::Free $R5
  ${EndIf}
  System::Call 'user32::SetWindowPos(i $LDS.Dialog, i 0, i 0, i 0, i $R2, i $R3, i 0x0014)'
  FindWindow $R4 "#32770" "" $HWNDPARENT
  ${If} $R4 != 0
    System::Call 'user32::SetWindowPos(i $R4, i 0, i 12, i 12, i $R2, i $R3, i 0x0004)'
  ${EndIf}
  ; The wizard sizes every page to the rect of the child-rect placeholder
  ; (control 1018 on the main window) when nsDialogs::Show re-lays-out. Grow
  ; that placeholder too, or the page snaps back to the stock 546x365 template.
  GetDlgItem $R4 $HWNDPARENT 1018
  ${If} $R4 != 0
    System::Call 'user32::SetWindowPos(i $R4, i 0, i 12, i 12, i $R2, i $R3, i 0x0004)'
  ${EndIf}
  System::Alloc 16
  Pop $R5
  System::Call 'user32::GetWindowRect(i $HWNDPARENT, i $R5)'
  System::Call '*$R5(i .R6, i .R7, i .R8, i .R9)'
  System::Free $R5
  IntOp $R8 $R8 - $R6   ; window w
  IntOp $R9 $R9 - $R7   ; window h
  System::Alloc 16
  Pop $R5
  System::Call 'user32::GetClientRect(i $HWNDPARENT, i $R5)'
  System::Call '*$R5(i 0, i 0, i .R0, i .R1)'   ; current client w/h
  System::Free $R5
  IntOp $R2 $R2 + 24
  IntOp $R3 $R3 + 24
  IntOp $R0 $R2 - $R0   ; extra w
  IntOp $R1 $R3 - $R1   ; extra h
  IntOp $R8 $R8 + $R0
  IntOp $R9 $R9 + $R1
  System::Call 'user32::GetSystemMetrics(i 0) i .R6'
  System::Call 'user32::GetSystemMetrics(i 1) i .R7'
  IntOp $R6 $R6 - $R8
  IntOp $R6 $R6 / 2
  IntOp $R7 $R7 - $R9
  IntOp $R7 $R7 / 2
  System::Call 'user32::SetWindowPos(i $HWNDPARENT, i 0, i $R6, i $R7, i $R8, i $R9, i 0x0004)'
  ; fit diagnostics (local temp file, read by the CI driver; never leaves the machine)
  System::Alloc 16
  Pop $R5
  System::Call 'user32::GetWindowRect(i $HWNDPARENT, i $R5)'
  System::Call '*$R5(i .R6, i .R7, i .R8, i .R9)'
  System::Free $R5
  FileOpen $R0 "$TEMP\lds-fit.log" a
  FileWrite $R0 "fit target client=$R2x$R3 window now=$R6,$R7,$R8,$R9$\r$\n"
  FileClose $R0
!macroend

; Post-Show re-fit. nsDialogs::Show re-lays-out the wizard to the 1018
; template AFTER the page function's pre-Show sizing, so LDS_FITPAGE must run
; again inside Show's message loop (one-shot timer). Run 47098250565 proved
; the pre-Show fit alone is discarded: every page rendered clipped at 546x365.
Function lds.fitTick
  ${NSD_KillTimer} lds.fitTick
  !insertmacro LDS_FITPAGE
FunctionEnd

Function un.ldsFitTick
  ${NSD_KillTimer} un.ldsFitTick
  !insertmacro LDS_FITPAGE
FunctionEnd

; Move/resize a control by PIXELS (stock instfiles controls, frame-relative).
!macro LDS_MOVECTRL_PX hwnd x y w h
  System::Call 'user32::SetWindowPos(i ${hwnd}, i 0, i ${x}, i ${y}, i ${w}, i ${h}, i 0x0004)'
!macroend

; Reads the instfiles frame client size into $R0 (w) / $R1 (h); frame in $R4.
!macro LDS_FRAMECLIENT
  FindWindow $R4 "#32770" "" $HWNDPARENT
  System::Alloc 16
  Pop $R5
  System::Call 'user32::GetClientRect(i $R4, i $R5)'
  System::Call '*$R5(i 0, i 0, i .R0, i .R1)'
  System::Free $R5
!macroend

!macro LDS_HIDE_CHROME
  ${ForEach} $R9 1 3 + 1
    GetDlgItem $0 $HWNDPARENT $R9
    ${If} $0 != 0
      ShowWindow $0 ${SW_HIDE}
    ${EndIf}
  ${Next}
  GetDlgItem $0 $HWNDPARENT 1028
  ${If} $0 != 0
    ShowWindow $0 ${SW_HIDE}
  ${EndIf}
!macroend

!macro LDS_HEADER
  ${NSD_CreateBitmap} 0u 0u ${LDS_PW}u ${LDS_HEAD_H}u ""
  Pop $0
  ${NSD_SetStretchedImage} $0 "$PLUGINSDIR\header.bmp" $LDS.Img
  ; brand text is runtime, not baked: rebrand via LDS_BRAND, no asset regen
  !insertmacro LDS_LABEL_T 35 11 240 13 "${LDS_BRAND}" $LDS.FontBrand ${LDS_COL_MUTED}
!macroend

!macro LDS_LABEL x y w h text font color
  ${NSD_CreateLabel} ${x}u ${y}u ${w}u ${h}u "${text}"
  Pop $0
  SendMessage $0 ${WM_SETFONT} ${font} 1
  SetCtlColors $0 ${color} ${LDS_COL_BG}
!macroend

; Label on top of a bitmap (header band): transparent background.
!macro LDS_LABEL_T x y w h text font color
  ${NSD_CreateLabel} ${x}u ${y}u ${w}u ${h}u "${text}"
  Pop $0
  SendMessage $0 ${WM_SETFONT} ${font} 1
  SetCtlColors $0 ${color} transparent
!macroend

!macro LDS_DOT x y color
  ${NSD_CreateLabel} ${x}u ${y}u 8u 12u "•"
  Pop $0
  SendMessage $0 ${WM_SETFONT} $LDS.FontSmall 1
  SetCtlColors $0 ${color} ${LDS_COL_BG}
!macroend

!macro LDS_BBTN x y w h bmp var fn
  ${NSD_CreateBitmap} ${x}u ${y}u ${w}u ${h}u ""
  Pop ${var}
  ${NSD_SetStretchedImage} ${var} "$PLUGINSDIR\${bmp}" $LDS.Img
  ${NSD_OnClick} ${var} ${fn}
!macroend

; Called from .onGUIInit / un.onGUIInit: dark frame + hide stock chrome.
!macro LDS_OUTER_STYLE
  SetCtlColors $HWNDPARENT ${LDS_COL_FG} ${LDS_COL_BG}
  !insertmacro LDS_HIDE_CHROME
!macroend

; ---------------------------------------------------------------------------
Function lds.welcome
  nsDialogs::Create 1018
  Pop $LDS.Dialog
  ${If} $LDS.Dialog == error
    Abort
  ${EndIf}
  SetCtlColors $LDS.Dialog ${LDS_COL_FG} ${LDS_COL_BG}
  !insertmacro LDS_HIDE_CHROME
  !insertmacro LDS_FITPAGE
  !insertmacro LDS_HEADER
  !insertmacro LDS_LABEL ${LDS_MX} 54 296 22 "${LDS_APP_NAME}" $LDS.FontTitle ${LDS_COL_FG}
  !ifdef LDS_APP_TAGLINE
    !if "${LDS_APP_TAGLINE}" != ""
      !insertmacro LDS_LABEL ${LDS_MX} 80 296 13 "${LDS_APP_TAGLINE}" $LDS.FontBase ${LDS_COL_MUTED}
    !endif
  !endif
  !ifdef LDS_CHIP1
    !if "${LDS_CHIP1}" != ""
      !insertmacro LDS_DOT 25 104 0x00FF840A
      !insertmacro LDS_LABEL 33 102 90 12 "${LDS_CHIP1}" $LDS.FontSmall ${LDS_COL_FG}
    !endif
  !endif
  !ifdef LDS_CHIP2
    !if "${LDS_CHIP2}" != ""
      !insertmacro LDS_DOT 131 104 0x000A9FFF
      !insertmacro LDS_LABEL 139 102 96 12 "${LDS_CHIP2}" $LDS.FontSmall ${LDS_COL_FG}
    !endif
  !endif
  !ifdef LDS_CHIP3
    !if "${LDS_CHIP3}" != ""
      !insertmacro LDS_DOT 241 104 0x0058D130
      !insertmacro LDS_LABEL 249 102 90 12 "${LDS_CHIP3}" $LDS.FontSmall ${LDS_COL_FG}
    !endif
  !endif
  !ifdef LDS_APP_CREDIT
    !if "${LDS_APP_CREDIT}" != ""
      !insertmacro LDS_LABEL ${LDS_MX} 124 296 13 "${LDS_APP_CREDIT}" $LDS.FontSmall ${LDS_COL_MUTED}
    !endif
  !endif
  !insertmacro LDS_BBTN ${LDS_MX} ${LDS_BTN_Y} ${LDS_BTN_G} ${LDS_BTN_H} btn-cancel.bmp $1 lds.cancel
  !if ${LDS_DIR_PAGE} == 1
    !insertmacro LDS_BBTN 152 ${LDS_BTN_Y} ${LDS_BTN_W} ${LDS_BTN_H} btn-customize.bmp $2 lds.customize
  !endif
  !insertmacro LDS_BBTN 240 ${LDS_BTN_Y} ${LDS_BTN_W} ${LDS_BTN_H} btn-install.bmp $3 lds.install
  ${NSD_CreateTimer} lds.fitTick 250
  nsDialogs::Show
FunctionEnd

Function lds.cancel
  MessageBox MB_YESNO|MB_ICONQUESTION "Cancel ${LDS_APP_NAME} setup?" IDYES lds_quit
  Return
  lds_quit:
  Quit
FunctionEnd

Function lds.install
  StrCpy $LDS.WantDir 0
  SendMessage $HWNDPARENT 0x408 1 ""
FunctionEnd

Function lds.customize
  StrCpy $LDS.WantDir 1
  SendMessage $HWNDPARENT 0x408 1 ""
FunctionEnd

; ---------------------------------------------------------------------------
Function lds.dir
  ${If} $LDS.WantDir != 1
    Abort
  ${EndIf}
  nsDialogs::Create 1018
  Pop $LDS.Dialog
  ${If} $LDS.Dialog == error
    Abort
  ${EndIf}
  SetCtlColors $LDS.Dialog ${LDS_COL_FG} ${LDS_COL_BG}
  !insertmacro LDS_HIDE_CHROME
  !insertmacro LDS_FITPAGE
  !insertmacro LDS_HEADER
  !insertmacro LDS_LABEL ${LDS_MX} 54 296 20 "Choose where ${LDS_APP_NAME} goes" $LDS.FontTitle ${LDS_COL_FG}
  !insertmacro LDS_LABEL ${LDS_MX} 80 296 13 "Per-user install. No admin rights needed." $LDS.FontBase ${LDS_COL_MUTED}
  ${NSD_CreateText} 24u 102u 236u 16u "$INSTDIR"
  Pop $LDS.DirField
  SendMessage $LDS.DirField ${WM_SETFONT} $LDS.FontBase 1
  SetCtlColors $LDS.DirField ${LDS_COL_FG} 0x00171211
  !insertmacro LDS_BBTN 268 102 52 16 btn-browse.bmp $1 lds.browse
  !insertmacro LDS_BBTN 172 ${LDS_BTN_Y} ${LDS_BTN_G} ${LDS_BTN_H} btn-back.bmp    $2 lds.back
  !insertmacro LDS_BBTN 240 ${LDS_BTN_Y} ${LDS_BTN_W} ${LDS_BTN_H} btn-install.bmp $3 lds.dirgo
  ${NSD_CreateTimer} lds.fitTick 250
  nsDialogs::Show
FunctionEnd

Function lds.browse
  nsDialogs::SelectFolderDialog "Choose the install folder" "$INSTDIR"
  Pop $0
  ${If} $0 != error
    ${NSD_SetText} $LDS.DirField $0
  ${EndIf}
FunctionEnd

Function lds.back
  SendMessage $HWNDPARENT 0x408 -1 ""
FunctionEnd

Function lds.dirgo
  ${NSD_GetText} $LDS.DirField $0
  ${If} $0 != ""
    StrCpy $INSTDIR $0
  ${EndIf}
  SendMessage $HWNDPARENT 0x408 1 ""
FunctionEnd

; ---------------------------------------------------------------------------
; instfiles theming (the real install page, restyled and relaid out in place)
Function lds.instshow
  !insertmacro LDS_HIDE_CHROME
  !insertmacro LDS_FRAMECLIENT
  ${If} $R4 != 0
    SetCtlColors $R4 ${LDS_COL_FG} ${LDS_COL_BG}
    ; px positions: margin 24/344 of width, rows by proportion of the 192 page
    IntOp $R6 $R0 * 24
    IntOp $R6 $R6 / 344    ; mx
    IntOp $R7 $R0 - $R6
    IntOp $R7 $R7 - $R6         ; content w
    IntOp $R8 $R1 * 52
    IntOp $R8 $R8 / 192    ; status y
    IntOp $R9 $R1 * 12
    IntOp $R9 $R9 / 192    ; status h
    GetDlgItem $1 $R4 1006
    ${If} $1 != 0
      SendMessage $1 ${WM_SETFONT} $LDS.FontBase 1
      SetCtlColors $1 ${LDS_COL_FG} ${LDS_COL_BG}
      !insertmacro LDS_MOVECTRL_PX $1 $R6 $R8 $R7 $R9
    ${EndIf}
    IntOp $R8 $R1 * 72
    IntOp $R8 $R8 / 192    ; bar y
    IntOp $R9 $R1 * 8
    IntOp $R9 $R9 / 192     ; bar h
    GetDlgItem $1 $R4 1004
    ${If} $1 != 0
      SendMessage $1 0x0401 0 ${LDS_COL_BG}   ; PBM_SETBKCOLOR
      SendMessage $1 0x0409 0 ${LDS_COL_BLUE} ; PBM_SETBARCOLOR
      !insertmacro LDS_MOVECTRL_PX $1 $R6 $R8 $R7 $R9
    ${EndIf}
    IntOp $R8 $R1 * 88
    IntOp $R8 $R8 / 192    ; list y
    IntOp $R9 $R1 - $R8
    IntOp $R9 $R9 - $R6         ; list h (to bottom margin)
    GetDlgItem $1 $R4 1016
    ${If} $1 != 0
      SendMessage $1 ${WM_SETFONT} $LDS.FontSmall 1
      SetCtlColors $1 ${LDS_COL_MUTED} ${LDS_COL_BG}
      !insertmacro LDS_MOVECTRL_PX $1 $R6 $R8 $R7 $R9
    ${EndIf}
  ${EndIf}
FunctionEnd

; ---------------------------------------------------------------------------
Function lds.finish
  nsDialogs::Create 1018
  Pop $LDS.Dialog
  ${If} $LDS.Dialog == error
    Abort
  ${EndIf}
  SetCtlColors $LDS.Dialog ${LDS_COL_FG} ${LDS_COL_BG}
  !insertmacro LDS_HIDE_CHROME
  !insertmacro LDS_FITPAGE
  !insertmacro LDS_HEADER
  ${NSD_CreateBitmap} 24u 54u 24u 24u ""
  Pop $0
  ${NSD_SetStretchedImage} $0 "$PLUGINSDIR\check.bmp" $LDS.Img
  !insertmacro LDS_LABEL 56 58 264 20 "${LDS_APP_NAME} is installed" $LDS.FontTitle ${LDS_COL_FG}
  !insertmacro LDS_LABEL 56 82 264 13 "Open it from the Start menu or the desktop shortcut." $LDS.FontBase ${LDS_COL_MUTED}
  !if ${LDS_LAUNCH} == 1
    ${NSD_CreateCheckbox} 24u 116u 220u 14u "Launch ${LDS_APP_NAME} when I close"
    Pop $1
    SendMessage $1 ${WM_SETFONT} $LDS.FontBase 1
    SetCtlColors $1 ${LDS_COL_FG} ${LDS_COL_BG}
    ${NSD_SetState} $1 ${BST_CHECKED}
    StrCpy $LDS.Launch 1
    ${NSD_OnClick} $1 lds.launchtoggle
  !endif
  !insertmacro LDS_BBTN 240 ${LDS_BTN_Y} ${LDS_BTN_W} ${LDS_BTN_H} btn-close.bmp $3 lds.close
  ${NSD_CreateTimer} lds.fitTick 250
  nsDialogs::Show
FunctionEnd

Function lds.launchtoggle
  ${NSD_GetState} $1 $0
  ${If} $0 == ${BST_CHECKED}
    StrCpy $LDS.Launch 1
  ${Else}
    StrCpy $LDS.Launch 0
  ${EndIf}
FunctionEnd

Function lds.close
  ${If} $LDS.Launch == 1
    Exec "$INSTDIR\${LDS_APP_EXE}"
  ${EndIf}
  SendMessage $HWNDPARENT ${WM_CLOSE} 0 0
FunctionEnd

; ---------------------------------------------------------------------------
; Uninstaller confirm page (call as: UninstPage custom un.ldsConfirm)
Function un.ldsConfirm
  nsDialogs::Create 1018
  Pop $LDS.Dialog
  ${If} $LDS.Dialog == error
    Abort
  ${EndIf}
  SetCtlColors $LDS.Dialog ${LDS_COL_FG} ${LDS_COL_BG}
  !insertmacro LDS_HIDE_CHROME
  !insertmacro LDS_FITPAGE
  !insertmacro LDS_HEADER
  !insertmacro LDS_LABEL ${LDS_MX} 54 296 20 "Remove ${LDS_APP_NAME}?" $LDS.FontTitle ${LDS_COL_FG}
  !insertmacro LDS_LABEL ${LDS_MX} 80 296 26 "The app and its shortcuts are removed. Your copied files are never touched." $LDS.FontBase ${LDS_COL_MUTED}
  ; remove-complete vs app-only: unchecked = app-only (settings and logs stay)
  ${NSD_CreateCheckbox} 24u 112u 296u 14u "Also remove my settings and logs"
  Pop $LDS.UnAllCb
  SendMessage $LDS.UnAllCb ${WM_SETFONT} $LDS.FontBase 1
  SetCtlColors $LDS.UnAllCb ${LDS_COL_FG} ${LDS_COL_BG}
  ${NSD_OnClick} $LDS.UnAllCb un.ldsAllToggle
  StrCpy $LDS.UnAll 0
  !insertmacro LDS_BBTN 172 ${LDS_BTN_Y} ${LDS_BTN_G} ${LDS_BTN_H} btn-cancel.bmp    $1 un.ldsCancel
  !insertmacro LDS_BBTN 240 ${LDS_BTN_Y} ${LDS_BTN_W} ${LDS_BTN_H} btn-uninstall.bmp $2 un.ldsGo
  ${NSD_CreateTimer} un.ldsFitTick 250
  nsDialogs::Show
FunctionEnd

Function un.ldsAllToggle
  ${NSD_GetState} $LDS.UnAllCb $1
  ${If} $1 == ${BST_CHECKED}
    StrCpy $LDS.UnAll 1
  ${Else}
    StrCpy $LDS.UnAll 0
  ${EndIf}
FunctionEnd

Function un.ldsCancel
  Quit
FunctionEnd

Function un.ldsGo
  SendMessage $HWNDPARENT 0x408 1 ""
FunctionEnd

Function un.ldsInstShow
  !insertmacro LDS_HIDE_CHROME
  !insertmacro LDS_FRAMECLIENT
  ${If} $R4 != 0
    SetCtlColors $R4 ${LDS_COL_FG} ${LDS_COL_BG}
    ; px positions: margin 24/344 of width, rows by proportion of the 192 page
    IntOp $R6 $R0 * 24
    IntOp $R6 $R6 / 344    ; mx
    IntOp $R7 $R0 - $R6
    IntOp $R7 $R7 - $R6         ; content w
    IntOp $R8 $R1 * 52
    IntOp $R8 $R8 / 192    ; status y
    IntOp $R9 $R1 * 12
    IntOp $R9 $R9 / 192    ; status h
    GetDlgItem $1 $R4 1006
    ${If} $1 != 0
      SendMessage $1 ${WM_SETFONT} $LDS.FontBase 1
      SetCtlColors $1 ${LDS_COL_FG} ${LDS_COL_BG}
      !insertmacro LDS_MOVECTRL_PX $1 $R6 $R8 $R7 $R9
    ${EndIf}
    IntOp $R8 $R1 * 72
    IntOp $R8 $R8 / 192    ; bar y
    IntOp $R9 $R1 * 8
    IntOp $R9 $R9 / 192     ; bar h
    GetDlgItem $1 $R4 1004
    ${If} $1 != 0
      SendMessage $1 0x0401 0 ${LDS_COL_BG}   ; PBM_SETBKCOLOR
      SendMessage $1 0x0409 0 ${LDS_COL_BLUE} ; PBM_SETBARCOLOR
      !insertmacro LDS_MOVECTRL_PX $1 $R6 $R8 $R7 $R9
    ${EndIf}
    IntOp $R8 $R1 * 88
    IntOp $R8 $R8 / 192    ; list y
    IntOp $R9 $R1 - $R8
    IntOp $R9 $R9 - $R6         ; list h (to bottom margin)
    GetDlgItem $1 $R4 1016
    ${If} $1 != 0
      SendMessage $1 ${WM_SETFONT} $LDS.FontSmall 1
      SetCtlColors $1 ${LDS_COL_MUTED} ${LDS_COL_BG}
      !insertmacro LDS_MOVECTRL_PX $1 $R6 $R8 $R7 $R9
    ${EndIf}
  ${EndIf}
FunctionEnd

!endif ; LDS_MODERN_NSH
