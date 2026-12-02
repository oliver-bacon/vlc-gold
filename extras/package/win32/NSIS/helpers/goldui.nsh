; VLC Gold: the installer and uninstaller in the style of the app's Settings
; window: a panel of steps on the left (the current one highlighted, its icon
; in the accent color), the page on the right with an accent heading, a title
; and the text, flat buttons with rounded corners. Colors, fonts and sizes of
; the dark theme of the app (style/systempalette.hpp).
;
; All controls are drawn by us: the native buttons, header, lines and branding
; of the NSIS window are hidden. Sizes are given in pixels at 96 DPI and scaled
; with the DPI of the window (ManifestDPIAware).

!include nsDialogs.nsh
!include LogicLib.nsh
!include Sections.nsh
!include WinMessages.nsh

; app palette (COLORREF values are BGR; grays are the same either way)
!define GOLD_BG        0x0E0E0E   ; Dark/BG/B1, window
!define GOLD_PANEL     0x1B1B1B   ; Dark/BG/A3, step panel, fields
!define GOLD_SELECTED  0x222222   ; Dark/BG/A1, current step, secondary buttons
!define GOLD_BOX       0x2E2E2E   ; unchecked box
!define GOLD_FG        0xEAEAEA   ; Dark/FG/1
!define GOLD_FG2       0xC6C6C6   ; Dark/FG/2, finished steps
!define GOLD_DIM       0x8F8F8F   ; Dark/FG/A2, secondary text
!define GOLD_ACCENT    0xD37918   ; Dark/Accent/Main (SetCtlColors takes RGB)
!define GOLD_ON_ACCENT 0x161616   ; Dark/FG/B1, text on the accent

; static control styles
!define GOLD_SS_CENTER      0x1
!define GOLD_SS_ICON        0x3
!define GOLD_SS_NOTIFY      0x100
!define GOLD_SS_CENTERIMAGE 0x200
!define GOLD_SS_ENDELLIPSIS 0x4000
!define GOLD_WS_CHILDVIS    0x50000000 ; WS_CHILD | WS_VISIBLE
!define GOLD_WS_CLIPSIB     0x04000000
; combinations, for CreateWindowExW (the System plugin takes one number)
!define GOLD_ST_CELL        0x201      ; SS_CENTER | SS_CENTERIMAGE
!define GOLD_ST_LINE        0x4200     ; SS_CENTERIMAGE | SS_ENDELLIPSIS
!define GOLD_ST_ICONIMG     0x203      ; SS_ICON | SS_CENTERIMAGE
!define GOLD_ST_VCENTER     0x200      ; SS_CENTERIMAGE

Var GoldDpi
Var GoldFace
Var GoldIconFace
Var GoldFontTitle
Var GoldFontBody
Var GoldFontBold
Var GoldFontBrand
Var GoldFontIcon
Var GoldFontCheck
Var GoldFontLink
Var GoldCW          ; size of the page area, in pixels
Var GoldCH
Var GoldStepCount
Var GoldPanel
Var GoldSI1
Var GoldSI2
Var GoldSI3
Var GoldSI4
Var GoldSI5
Var GoldSI6
Var GoldST1
Var GoldST2
Var GoldST3
Var GoldST4
Var GoldST5
Var GoldST6
Var GoldPage
Var GoldOpt1
Var GoldOpt2
Var GoldOpt3
Var GoldOpt4
Var GoldOpt5
Var GoldBox1
Var GoldBox2
Var GoldBox3
Var GoldBox4
Var GoldBox5
Var GoldDirEdit
Var GoldInstfilesDone

; ${GoldPx} $out 24 -> 24 px at 96 DPI, scaled to the window's DPI
!macro GoldPx OUT VAL
  IntOp ${OUT} ${VAL} * $GoldDpi
  IntOp ${OUT} ${OUT} / 96
!macroend
!define GoldPx "!insertmacro GoldPx"

; rounded corners for a control of W x H pixels
!macro GoldRound HWND W H RADIUS
  Push $7
  Push $9
  IntOp $7 ${W} + 1
  IntOp $9 ${H} + 1
  System::Call 'gdi32::CreateRoundRectRgn(i 0, i 0, i r7, i r9, i ${RADIUS}, i ${RADIUS})p.r9'
  System::Call 'user32::SetWindowRgn(p ${HWND}, p r9, i 1)'
  Pop $9
  Pop $7
!macroend
!define GoldRound "!insertmacro GoldRound"

!macro GoldRepaint HWND
  System::Call 'user32::InvalidateRect(p ${HWND}, p 0, i 1)'
!macroend
!define GoldRepaint "!insertmacro GoldRepaint"

; a static control in a parent window, at pixel coordinates (already scaled)
!macro GoldStatic OUT PARENT STYLE X Y W H TEXT FONT FG BG
  Push $9
  IntOp $9 ${GOLD_WS_CHILDVIS} | ${STYLE}
  System::Call 'user32::CreateWindowExW(i 0, w "STATIC", w "${TEXT}", i r9, i ${X}, i ${Y}, i ${W}, i ${H}, p ${PARENT}, p 0, p 0, p 0)p.s'
  Pop ${OUT}
  Pop $9
  SendMessage ${OUT} ${WM_SETFONT} ${FONT} 1
  SetCtlColors ${OUT} ${FG} ${BG}
!macroend
!define GoldStatic "!insertmacro GoldStatic"

; a static control of the current nsDialogs page
!macro GoldLabel OUT STYLE X Y W H TEXT FONT FG
  nsDialogs::CreateControl STATIC ${GOLD_WS_CHILDVIS}|${STYLE} 0 ${X} ${Y} ${W} ${H} "${TEXT}"
  Pop ${OUT}
  SendMessage ${OUT} ${WM_SETFONT} ${FONT} 1
  SetCtlColors ${OUT} ${FG} ${GOLD_BG}
!macroend
!define GoldLabel "!insertmacro GoldLabel"

; a flat button with rounded corners: accent (PRIMARY 1) or gray (0)
!macro GoldButton OUT X Y W H TEXT PRIMARY CALLBACK
  nsDialogs::CreateControl STATIC ${GOLD_WS_CHILDVIS}|${GOLD_SS_NOTIFY}|${GOLD_SS_CENTER}|${GOLD_SS_CENTERIMAGE}|${WS_TABSTOP} 0 ${X} ${Y} ${W} ${H} "${TEXT}"
  Pop ${OUT}
  SendMessage ${OUT} ${WM_SETFONT} $GoldFontBold 1
  !if ${PRIMARY} == 1
    SetCtlColors ${OUT} ${GOLD_ON_ACCENT} ${GOLD_ACCENT}
  !else
    SetCtlColors ${OUT} ${GOLD_FG} ${GOLD_SELECTED}
  !endif
  Push $8
  ${GoldPx} $8 8
  ${GoldRound} ${OUT} ${W} ${H} $8
  Pop $8
  ${NSD_OnClick} ${OUT} ${CALLBACK}
!macroend
!define GoldButton "!insertmacro GoldButton"

; one step of the panel: icon and name
!macro GoldStep I GLYPH NAME
  ${GoldPx} $R1 84
  ${GoldPx} $R2 38
  IntOp $R3 ${I} - 1
  IntOp $R3 $R3 * $R2
  IntOp $R1 $R1 + $R3           ; y
  ${GoldPx} $R2 36              ; row height
  ${GoldPx} $R3 16              ; x of the icon
  ${GoldPx} $R4 38              ; width of the icon cell
  ${GoldStatic} $GoldSI${I} $HWNDPARENT ${GOLD_ST_CELL} $R3 $R1 $R4 $R2 "${GLYPH}" $GoldFontIcon ${GOLD_DIM} ${GOLD_PANEL}
  IntOp $R3 $R3 + $R4
  ${GoldPx} $R4 166
  ${GoldStatic} $GoldST${I} $HWNDPARENT ${GOLD_ST_LINE} $R3 $R1 $R4 $R2 "${NAME}" $GoldFontBody ${GOLD_DIM} ${GOLD_PANEL}
!macroend

!macro GoldPaintStep I
  ${If} ${I} <= $GoldStepCount
    ${If} $R9 == ${I}
      SetCtlColors $GoldSI${I} ${GOLD_ACCENT} ${GOLD_SELECTED}
      SetCtlColors $GoldST${I} ${GOLD_FG} ${GOLD_SELECTED}
    ${ElseIf} $R9 > ${I}
      SetCtlColors $GoldSI${I} ${GOLD_FG2} ${GOLD_PANEL}
      SetCtlColors $GoldST${I} ${GOLD_FG2} ${GOLD_PANEL}
    ${Else}
      SetCtlColors $GoldSI${I} ${GOLD_DIM} ${GOLD_PANEL}
      SetCtlColors $GoldST${I} ${GOLD_DIM} ${GOLD_PANEL}
    ${EndIf}
    ${GoldRepaint} $GoldSI${I}
    ${GoldRepaint} $GoldST${I}
  ${EndIf}
!macroend

!macro GoldPaintBox I
  ${If} $GoldOpt${I} == 1
    SetCtlColors $GoldBox${I} ${GOLD_ON_ACCENT} ${GOLD_ACCENT}
    ${NSD_SetText} $GoldBox${I} ""
  ${Else}
    SetCtlColors $GoldBox${I} ${GOLD_DIM} ${GOLD_BOX}
    ${NSD_SetText} $GoldBox${I} ""
  ${EndIf}
  ${GoldRepaint} $GoldBox${I}
!macroend

; an option of a page: a box with a check and its text, both clickable;
; ROW is the row number (0 is the first)
!macro GoldOption I ROW TEXT TOGGLE
  ${GoldPx} $R1 116
  ${GoldPx} $R2 40
  IntOp $R2 $R2 * ${ROW}
  IntOp $R1 $R1 + $R2           ; y of the row
  ${GoldPx} $R2 20              ; box size
  nsDialogs::CreateControl STATIC ${GOLD_WS_CHILDVIS}|${GOLD_SS_NOTIFY}|${GOLD_SS_CENTER}|${GOLD_SS_CENTERIMAGE} 0 0 $R1 $R2 $R2 ""
  Pop $GoldBox${I}
  SendMessage $GoldBox${I} ${WM_SETFONT} $GoldFontCheck 1
  ${GoldPx} $R3 5
  ${GoldRound} $GoldBox${I} $R2 $R2 $R3
  nsDialogs::SetUserData $GoldBox${I} ${I}
  ${NSD_OnClick} $GoldBox${I} ${TOGGLE}
  ${GoldPx} $R3 34
  IntOp $R4 $GoldCW - $R3
  ${GoldLabel} $R5 ${GOLD_SS_NOTIFY}|${GOLD_SS_CENTERIMAGE} $R3 $R1 $R4 $R2 "${TEXT}" $GoldFontBody ${GOLD_FG}
  nsDialogs::SetUserData $R5 ${I}
  ${NSD_OnClick} $R5 ${TOGGLE}
  !insertmacro GoldPaintBox ${I}
!macroend

; accent heading, title and text at the top of a page
!macro GoldHeader HEADING TITLE TEXT
  ${GoldPx} $R1 22
  ${GoldLabel} $R0 0 0 0 $GoldCW $R1 "${HEADING}" $GoldFontBold ${GOLD_ACCENT}
  ${GoldPx} $R1 24
  ${GoldPx} $R2 40
  ${GoldLabel} $R0 0 0 $R1 $GoldCW $R2 "${TITLE}" $GoldFontTitle ${GOLD_FG}
  ${GoldPx} $R1 70
  ${GoldPx} $R2 44
  ${GoldLabel} $R0 0 0 $R1 $GoldCW $R2 "${TEXT}" $GoldFontBody ${GOLD_DIM}
!macroend

; buttons at the bottom right: the primary one on the right; SECONDARY may
; be empty
!macro GoldButtons PRIMARY PRIMARY_CB PRIMARY_W SECONDARY SECONDARY_CB
  ${GoldPx} $R2 36
  IntOp $R1 $GoldCH - $R2       ; y
  ${GoldPx} $R3 ${PRIMARY_W}
  IntOp $R4 $GoldCW - $R3       ; x
  ${GoldButton} $R0 $R4 $R1 $R3 $R2 "${PRIMARY}" 1 ${PRIMARY_CB}
  !if "${SECONDARY}" != ""
    ${GoldPx} $R3 104
    ${GoldPx} $R5 8
    IntOp $R4 $R4 - $R5
    IntOp $R4 $R4 - $R3
    ${GoldButton} $R0 $R4 $R1 $R3 $R2 "${SECONDARY}" 0 ${SECONDARY_CB}
  !endif
!macroend

; the progress page of NSIS in the same style: title, a thin accent bar and
; the current file below it; the log and its button hidden
!macro GoldInstfilesPage HEADING TITLE
  FindWindow $0 "#32770" "" $HWNDPARENT
  SetCtlColors $0 ${GOLD_FG} ${GOLD_BG}
  ${If} $GoldInstfilesDone != 1
    StrCpy $GoldInstfilesDone 1
    ${GoldPx} $R1 22
    ${GoldStatic} $R0 $0 0 0 0 $GoldCW $R1 "${HEADING}" $GoldFontBold ${GOLD_ACCENT} ${GOLD_BG}
    ${GoldPx} $R1 24
    ${GoldPx} $R2 40
    ${GoldStatic} $R0 $0 0 0 $R1 $GoldCW $R2 "${TITLE}" $GoldFontTitle ${GOLD_FG} ${GOLD_BG}
  ${EndIf}
  GetDlgItem $1 $0 1016          ; log
  ShowWindow $1 ${SW_HIDE}
  GetDlgItem $1 $0 1027          ; "Show details"
  ShowWindow $1 ${SW_HIDE}
  GetDlgItem $1 $0 1004          ; progress bar
  System::Call 'uxtheme::SetWindowTheme(p r1, w " ", w " ")'
  System::Call 'user32::GetWindowLongW(p r1, i -16)i.r2'
  IntOp $2 $2 & 0xFF7FFFFF       ; no WS_BORDER
  IntOp $2 $2 | 1                ; PBS_SMOOTH
  System::Call 'user32::SetWindowLongW(p r1, i -16, i r2)'
  System::Call 'user32::SetWindowLongW(p r1, i -20, i 0)'
  SendMessage $1 0x0409 0 0x1879D3   ; PBM_SETBARCOLOR, the accent as BGR
  SendMessage $1 0x2001 0 ${GOLD_SELECTED} ; PBM_SETBKCOLOR
  ${GoldPx} $R1 96
  ${GoldPx} $R2 6
  System::Call 'user32::SetWindowPos(p r1, p 0, i 0, i R1, i $GoldCW, i R2, i 0x34)'
  GetDlgItem $1 $0 1006          ; current file
  SendMessage $1 ${WM_SETFONT} $GoldFontBody 1
  SetCtlColors $1 ${GOLD_DIM} ${GOLD_BG}
  ${GoldPx} $R1 114
  ${GoldPx} $R2 24
  System::Call 'user32::SetWindowPos(p r1, p 0, i 0, i R1, i $GoldCW, i R2, i 0x14)'
!macroend

!macro GOLD_UI_COMMON UN

; fonts of the app: Segoe UI Variable and the Fluent icons on Windows 11,
; Segoe UI and the MDL2 icons before
Function ${UN}GoldFonts
  ${If} ${AtLeastWin11}
    StrCpy $GoldFace "Segoe UI Variable Text"
    StrCpy $GoldIconFace "Segoe Fluent Icons"
  ${Else}
    StrCpy $GoldFace "Segoe UI"
    StrCpy $GoldIconFace "Segoe MDL2 Assets"
  ${EndIf}
  CreateFont $GoldFontTitle $GoldFace 17 600
  CreateFont $GoldFontBody $GoldFace 10 400
  CreateFont $GoldFontBold $GoldFace 10 600
  CreateFont $GoldFontBrand $GoldFace 12 600
  CreateFont $GoldFontLink $GoldFace 10 400 /UNDERLINE
  CreateFont $GoldFontIcon $GoldIconFace 12 400
  CreateFont $GoldFontCheck $GoldIconFace 9 600
FunctionEnd

; the window: dark title bar, size, hidden native controls, step panel
Function ${UN}GoldWindowBase
  System::Call 'user32::GetDpiForWindow(p $HWNDPARENT)i.r0'
  ${If} $0 < 48
    StrCpy $0 96
  ${EndIf}
  StrCpy $GoldDpi $0
  Call ${UN}GoldFonts

  ; dark title bar (Windows 10 20H1+: 20, before: 19), title bar colors of
  ; the app on Windows 11
  System::Call '*(i 1)p.r1'
  System::Call 'dwmapi::DwmSetWindowAttribute(p $HWNDPARENT, i 20, p r1, i 4)i.r2'
  ${If} $2 != 0
    System::Call 'dwmapi::DwmSetWindowAttribute(p $HWNDPARENT, i 19, p r1, i 4)'
  ${EndIf}
  System::Call '*$1(i ${GOLD_BG})'
  System::Call 'dwmapi::DwmSetWindowAttribute(p $HWNDPARENT, i 35, p r1, i 4)'
  System::Call '*$1(i 0x222222)'
  System::Call 'dwmapi::DwmSetWindowAttribute(p $HWNDPARENT, i 34, p r1, i 4)'
  System::Call '*$1(i 0xEAEAEA)'
  System::Call 'dwmapi::DwmSetWindowAttribute(p $HWNDPARENT, i 36, p r1, i 4)'
  System::Free $1

  ; hide everything NSIS put in the window
  StrCpy $1 0
  ${Do}
    FindWindow $1 "" "" $HWNDPARENT $1
    ${If} $1 == 0
      ${Break}
    ${EndIf}
    ShowWindow $1 ${SW_HIDE}
  ${Loop}
  SetCtlColors $HWNDPARENT ${GOLD_FG} ${GOLD_BG}

  ; client area of 780 x 500 px
  System::Call '*(i, i, i, i)p.r2'
  System::Call 'user32::GetWindowRect(p $HWNDPARENT, p r2)'
  System::Call '*$2(i .r3, i .r4, i .r5, i .r6)'
  System::Call 'user32::GetClientRect(p $HWNDPARENT, p r2)'
  System::Call '*$2(i, i, i .r7, i .r8)'
  System::Free $2
  IntOp $5 $5 - $3              ; window size
  IntOp $6 $6 - $4
  IntOp $7 $5 - $7              ; borders
  IntOp $8 $6 - $8
  ${GoldPx} $GoldCW 780
  ${GoldPx} $GoldCH 500
  IntOp $9 $GoldCW + $7         ; new window size
  IntOp $0 $GoldCH + $8
  IntOp $1 $5 - $9              ; keep it centered
  IntOp $1 $1 / 2
  IntOp $3 $3 + $1
  IntOp $1 $6 - $0
  IntOp $1 $1 / 2
  IntOp $4 $4 + $1
  System::Call 'user32::SetWindowPos(p $HWNDPARENT, p 0, i r3, i r4, i r9, i r0, i 0x14)'

  ; panel of the steps
  ${GoldPx} $R1 8
  ${GoldPx} $R2 212
  ${GoldPx} $R3 16
  IntOp $R3 $GoldCH - $R3
  ${GoldStatic} $GoldPanel $HWNDPARENT ${GOLD_WS_CLIPSIB} $R1 $R1 $R2 $R3 "" $GoldFontBody ${GOLD_FG} ${GOLD_PANEL}
  ${GoldPx} $R4 8
  ${GoldRound} $GoldPanel $R2 $R3 $R4

  ; cone and name at the top of the panel
  ${GoldPx} $R1 24
  ${GoldPx} $R2 28
  ${GoldStatic} $R5 $HWNDPARENT ${GOLD_ST_ICONIMG} $R1 $R1 $R2 $R2 "" $GoldFontBody ${GOLD_FG} ${GOLD_PANEL}
  System::Call 'kernel32::GetModuleHandleW(p 0)p.r1'
  System::Call 'user32::LoadImageW(p r1, p 103, i 1, i R2, i R2, i 0)p.r2'
  SendMessage $R5 0x0172 1 $2   ; STM_SETIMAGE, IMAGE_ICON
  ${GoldPx} $R1 62
  ${GoldPx} $R2 22
  ${GoldPx} $R3 140
  ${GoldPx} $R4 34
  ${GoldStatic} $R5 $HWNDPARENT ${GOLD_ST_VCENTER} $R1 $R2 $R3 $R4 "VLC Gold" $GoldFontBrand ${GOLD_FG} ${GOLD_PANEL}

  ; area of the pages, right of the panel
  GetDlgItem $0 $HWNDPARENT 1018
  ${GoldPx} $1 252
  ${GoldPx} $2 32
  ${GoldPx} $3 28
  IntOp $GoldCW $GoldCW - $1
  IntOp $GoldCW $GoldCW - $2
  ${GoldPx} $4 52
  IntOp $GoldCH $GoldCH - $4
  System::Call 'user32::SetWindowPos(p r0, p 0, i r1, i r3, i $GoldCW, i $GoldCH, i 0x14)'
FunctionEnd

; panel of the steps: the current one ($R9) highlighted
Function ${UN}GoldSelect
  Exch $R9
  !insertmacro GoldPaintStep 1
  !insertmacro GoldPaintStep 2
  !insertmacro GoldPaintStep 3
  !insertmacro GoldPaintStep 4
  !insertmacro GoldPaintStep 5
  !insertmacro GoldPaintStep 6
  ; the panel stays under the steps
  System::Call 'user32::SetWindowPos(p $GoldPanel, p 1, i 0, i 0, i 0, i 0, i 0x13)'
  ; NSIS shows its buttons again on every page
  GetDlgItem $0 $HWNDPARENT 1
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 2
  ShowWindow $0 ${SW_HIDE}
  GetDlgItem $0 $HWNDPARENT 3
  ShowWindow $0 ${SW_HIDE}
  Pop $R9
FunctionEnd

Function ${UN}GoldNewPage
  nsDialogs::Create 1018
  Pop $GoldPage
  SetCtlColors $GoldPage ${GOLD_FG} ${GOLD_BG}
FunctionEnd

Function ${UN}GoldNext
  Pop $0
  SendMessage $HWNDPARENT ${WM_COMMAND} 1 0
FunctionEnd

Function ${UN}GoldBack
  Pop $0
  SendMessage $HWNDPARENT ${WM_COMMAND} 3 0
FunctionEnd

Function ${UN}GoldCancel
  Pop $0
  SendMessage $HWNDPARENT ${WM_COMMAND} 2 0
FunctionEnd

Function ${UN}GoldToggle
  Pop $0
  nsDialogs::GetUserData $0
  Pop $1
  ${If} $1 == 1
    IntOp $GoldOpt1 1 - $GoldOpt1
    !insertmacro GoldPaintBox 1
  ${ElseIf} $1 == 2
    IntOp $GoldOpt2 1 - $GoldOpt2
    !insertmacro GoldPaintBox 2
  ${ElseIf} $1 == 3
    IntOp $GoldOpt3 1 - $GoldOpt3
    !insertmacro GoldPaintBox 3
  ${ElseIf} $1 == 4
    IntOp $GoldOpt4 1 - $GoldOpt4
    !insertmacro GoldPaintBox 4
  ${ElseIf} $1 == 5
    IntOp $GoldOpt5 1 - $GoldOpt5
    !insertmacro GoldPaintBox 5
  ${EndIf}
FunctionEnd


!macroend

!insertmacro GOLD_UI_COMMON ""
!insertmacro GOLD_UI_COMMON "un."

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; Installer pages

Function GoldWindow
  Call GoldWindowBase
  StrCpy $GoldStepCount 6
  !insertmacro GoldStep 1 "" "Welcome"
  !insertmacro GoldStep 2 "" "License"
  !insertmacro GoldStep 3 "" "Options"
  !insertmacro GoldStep 4 "" "Location"
  !insertmacro GoldStep 5 "" "Install"
  !insertmacro GoldStep 6 "" "Done"
  ; the license, for the link of its page
  InitPluginsDir
  File "/oname=$PLUGINSDIR\COPYING.txt" "COPYING.txt"
FunctionEnd

Function GoldWelcomePage
  ${If} $PerformUpdate == 1
    Abort
  ${EndIf}
  Push 1
  Call GoldSelect
  Call GoldNewPage
  ${If} $PreviousVersion != ""
    !insertmacro GoldHeader "Welcome" "Update VLC Gold" "VLC Gold is already installed on this computer. Setup updates it; your settings and media library stay as they are."
  ${Else}
    !insertmacro GoldHeader "Welcome" "Install VLC Gold" "VLC Gold plays your videos, music, discs and streams. Setup takes you through a few short steps."
  ${EndIf}
  !insertmacro GoldButtons "Next" GoldNext 120 "Cancel" GoldCancel
  nsDialogs::Show
FunctionEnd

Function GoldOpenLicense
  Pop $0
  ExecShell "open" "$PLUGINSDIR\COPYING.txt"
FunctionEnd

Function GoldLicensePage
  ${If} $PerformUpdate == 1
    Abort
  ${EndIf}
  Push 2
  Call GoldSelect
  Call GoldNewPage
  !insertmacro GoldHeader "License" "Free and open source" "VLC Gold is based on VLC media player. It is free software: you can use, share and change it under the GNU General Public License, version 2 or later."
  ${GoldPx} $R1 124
  ${GoldPx} $R2 24
  ${GoldLabel} $R0 ${GOLD_SS_NOTIFY}|${GOLD_SS_CENTERIMAGE} 0 $R1 $GoldCW $R2 "Read the full license" $GoldFontLink ${GOLD_ACCENT}
  ${NSD_OnClick} $R0 GoldOpenLicense
  !insertmacro GoldButtons "Next" GoldNext 120 "Back" GoldBack
  nsDialogs::Show
FunctionEnd

!macro GoldReadSection VAR SEC
  SectionGetFlags ${SEC} $0
  IntOp $0 $0 & ${SF_SELECTED}
  ${If} $0 != 0
    StrCpy ${VAR} 1
  ${Else}
    StrCpy ${VAR} 0
  ${EndIf}
!macroend

!macro GoldWriteSection VAR SEC
  ${If} ${VAR} == 1
    !insertmacro SelectSection ${SEC}
  ${Else}
    !insertmacro UnselectSection ${SEC}
  ${EndIf}
!macroend

; file types VLC opens by default (the ones selected by default)
!macro GoldAssocSection TYPE EXT
  !insertmacro GoldWriteSection $GoldOpt3 ${SEC_EXT_${TYPE}_${EXT}}
!macroend

Function GoldOptionsPage
  ${If} $PerformUpdate == 1
    Abort
  ${EndIf}
  Push 3
  Call GoldSelect
  Call GoldNewPage
  !insertmacro GoldHeader "Options" "Choose what to set up" "You can change these later in the Settings of VLC Gold and of Windows."
  !insertmacro GoldReadSection $GoldOpt1 ${SEC02a}
  !insertmacro GoldReadSection $GoldOpt2 ${SEC02b}
  !insertmacro GoldReadSection $GoldOpt3 ${SEC_EXT_Video_.mkv}
  !insertmacro GoldReadSection $GoldOpt4 ${SEC07}
  !insertmacro GoldReadSection $GoldOpt5 ${SEC05}
  !insertmacro GoldOption 1 0 "Start menu shortcut" GoldToggle
  !insertmacro GoldOption 2 1 "Desktop shortcut" GoldToggle
  !insertmacro GoldOption 3 2 "Open audio and video files with VLC Gold" GoldToggle
  !insertmacro GoldOption 4 3 "Play with VLC Gold in the File Explorer menu" GoldToggle
  !insertmacro GoldOption 5 4 "Play discs (DVD, Blu-ray, audio CD) with VLC Gold" GoldToggle
  !insertmacro GoldButtons "Next" GoldNext 120 "Back" GoldBack
  nsDialogs::Show
FunctionEnd

Function GoldOptionsLeave
  !insertmacro GoldWriteSection $GoldOpt1 ${SEC02a}
  !insertmacro GoldWriteSection $GoldOpt2 ${SEC02b}
  !insertmacro MacroAudioExtensions GoldAssocSection
  !insertmacro MacroVideoExtensions GoldAssocSection
  !insertmacro MacroOtherExtensions GoldAssocSection
  !insertmacro GoldWriteSection $GoldOpt4 ${SEC07}
  !insertmacro GoldWriteSection $GoldOpt5 ${SEC05}
FunctionEnd

Function GoldBrowse
  Pop $0
  ${NSD_GetText} $GoldDirEdit $1
  nsDialogs::SelectFolderDialog "Install VLC Gold in" "$1"
  Pop $1
  ${If} $1 != "error"
    ${NSD_SetText} $GoldDirEdit "$1"
  ${EndIf}
FunctionEnd

Function GoldLocationPage
  ${If} $PerformUpdate == 1
    Abort
  ${EndIf}
  Push 4
  Call GoldSelect
  Call GoldNewPage
  ${If} $ReinstallType != ""
    !insertmacro GoldHeader "Location" "Install location" "VLC Gold is updated in the folder it is installed in."
  ${Else}
    !insertmacro GoldHeader "Location" "Install location" "VLC Gold will be installed in this folder."
  ${EndIf}
  ; field: rounded panel with the path in it, Browse on its right
  ${GoldPx} $R1 124             ; y
  ${GoldPx} $R2 38              ; height
  ${GoldPx} $R3 112             ; Browse width
  ${GoldPx} $R4 8
  IntOp $R5 $GoldCW - $R3
  IntOp $R5 $R5 - $R4           ; field width
  ${If} $ReinstallType != ""
    StrCpy $R5 $GoldCW
  ${EndIf}
  ${GoldLabel} $R6 ${GOLD_WS_CLIPSIB} 0 $R1 $R5 $R2 "" $GoldFontBody ${GOLD_FG}
  SetCtlColors $R6 ${GOLD_FG} ${GOLD_PANEL}
  ${GoldPx} $R7 6
  ${GoldRound} $R6 $R5 $R2 $R7
  ${GoldPx} $R7 12
  ${GoldPx} $R8 20
  IntOp $R9 $R5 - $R7
  IntOp $R9 $R9 - $R7
  IntOp $0 $R2 - $R8
  IntOp $0 $0 / 2
  IntOp $0 $R1 + $0
  nsDialogs::CreateControl EDIT ${GOLD_WS_CHILDVIS}|${WS_TABSTOP}|${ES_AUTOHSCROLL} 0 $R7 $0 $R9 $R8 "$INSTDIR"
  Pop $GoldDirEdit
  SendMessage $GoldDirEdit ${WM_SETFONT} $GoldFontBody 1
  SetCtlColors $GoldDirEdit ${GOLD_FG} ${GOLD_PANEL}
  System::Call 'user32::SetWindowPos(p R6, p 1, i 0, i 0, i 0, i 0, i 0x13)'
  ${If} $ReinstallType != ""
    SendMessage $GoldDirEdit ${EM_SETREADONLY} 1 0
  ${Else}
    IntOp $R4 $R5 + $R4
    ${GoldButton} $R0 $R4 $R1 $R3 $R2 "Browse" 0 GoldBrowse
  ${EndIf}
  !insertmacro GoldButtons "Install" GoldNext 120 "Back" GoldBack
  nsDialogs::Show
FunctionEnd

Function GoldLocationLeave
  ${NSD_GetText} $GoldDirEdit $0
  ${If} $0 == ""
    Abort
  ${EndIf}
  StrCpy $INSTDIR $0
FunctionEnd

Function GoldInstfilesPre
  Push 5
  Call GoldSelect
FunctionEnd

Function GoldInstfilesShow
  !insertmacro GoldInstfilesPage "Install" "Installing VLC Gold"
FunctionEnd

Function GoldLaunch
  Pop $0
  Call AppExecAs
  SendMessage $HWNDPARENT ${WM_COMMAND} 1 0
FunctionEnd

Function GoldDonePage
  Push 6
  Call GoldSelect
  Call GoldNewPage
  !insertmacro GoldHeader "Done" "VLC Gold is ready" "Find it in the Start menu, or open your videos with it from File Explorer."
  !insertmacro GoldButtons "Launch VLC Gold" GoldLaunch 168 "Close" GoldNext
  nsDialogs::Show
FunctionEnd

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; Uninstaller pages

Function un.GoldWindow
  Call un.GoldWindowBase
  StrCpy $GoldStepCount 3
  !insertmacro GoldStep 1 "" "Uninstall"
  !insertmacro GoldStep 2 "" "Removing"
  !insertmacro GoldStep 3 "" "Done"
FunctionEnd

Function un.GoldConfirmPage
  Push 1
  Call un.GoldSelect
  Call un.GoldNewPage
  !insertmacro GoldHeader "Uninstall" "Remove VLC Gold" "VLC Gold will be removed from $INSTDIR."
  !insertmacro GoldReadSection $GoldOpt1 ${SEC92}
  !insertmacro GoldOption 1 0 "Also delete my settings, media library and cache" un.GoldToggle
  !insertmacro GoldButtons "Uninstall" un.GoldNext 120 "Cancel" un.GoldCancel
  nsDialogs::Show
FunctionEnd

Function un.GoldConfirmLeave
  !insertmacro GoldWriteSection $GoldOpt1 ${SEC92}
FunctionEnd

Function un.GoldInstfilesPre
  Push 2
  Call un.GoldSelect
FunctionEnd

Function un.GoldInstfilesShow
  !insertmacro GoldInstfilesPage "Removing" "Removing VLC Gold"
FunctionEnd

Function un.GoldDonePage
  Push 3
  Call un.GoldSelect
  Call un.GoldNewPage
  !insertmacro GoldHeader "Done" "VLC Gold was removed" "Thank you for using VLC Gold."
  !insertmacro GoldButtons "Close" un.GoldNext 120 "" ""
  nsDialogs::Show
FunctionEnd
