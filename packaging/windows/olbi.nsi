; =============================================================================
; OLBI — La Nuit de 23h42 (v1.0) — Installateur Windows 64-bit (NSIS MUI2)
; Installation utilisateur sans élévation UAC (RequestExecutionLevel user)
; =============================================================================

Target amd64-unicode
!include "MUI2.nsh"
!include "FileFunc.nsh"

!define APP_NAME "OLBI"
!define APP_FULL_NAME "OLBI — La Nuit de 23h42"
!ifndef APP_VERSION_SHORT
	!define APP_VERSION_SHORT "1.1"
!endif
!ifndef APP_VERSION
	!define APP_VERSION "1.1.0"
!endif
!define APP_PUBLISHER "OLBI"
!define APP_EXE "OLBI.exe"
!define UNINST_REG_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\OLBI"

Name "${APP_FULL_NAME} ${APP_VERSION}"
OutFile "..\..\dist\OLBI-v${APP_VERSION_SHORT}-Windows-Setup.exe"
InstallDir "$LOCALAPPDATA\OLBI"
InstallDirRegKey HKCU "${UNINST_REG_KEY}" "InstallLocation"
RequestExecutionLevel user
SetCompressor /SOLID lzma

; --- Interface Modern UI 2 ---
!define MUI_ABORTWARNING
!define MUI_ICON "..\..\assets\icons\olbi.ico"
!define MUI_UNICON "..\..\assets\icons\olbi.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Lancer ${APP_NAME} maintenant"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "French"

; --- Sections d'installation ---
Section "OLBI (jeu complet)" SecCore
	SectionIn RO
	SetOutPath "$INSTDIR"

	File "..\..\build\windows\${APP_EXE}"
	File "..\..\assets\icons\olbi.ico"

	; Désinstalleur autonome
	WriteUninstaller "$INSTDIR\Uninstall.exe"

	; Raccourcis Menu Démarrer
	CreateDirectory "$SMPROGRAMS\${APP_NAME}"
	CreateShortCut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\olbi.ico" 0
	CreateShortCut "$SMPROGRAMS\${APP_NAME}\Désinstaller ${APP_NAME}.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\olbi.ico" 0

	; Entrée Programmes et Fonctionnalités (HKCU, sans admin)
	${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
	IntFmt $0 "0x%08X" $0

	WriteRegStr HKCU "${UNINST_REG_KEY}" "DisplayName" "${APP_FULL_NAME}"
	WriteRegStr HKCU "${UNINST_REG_KEY}" "DisplayVersion" "${APP_VERSION}"
	WriteRegStr HKCU "${UNINST_REG_KEY}" "Publisher" "${APP_PUBLISHER}"
	WriteRegStr HKCU "${UNINST_REG_KEY}" "DisplayIcon" "$INSTDIR\olbi.ico"
	WriteRegStr HKCU "${UNINST_REG_KEY}" "InstallLocation" "$INSTDIR"
	WriteRegStr HKCU "${UNINST_REG_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
	WriteRegDWORD HKCU "${UNINST_REG_KEY}" "NoModify" 1
	WriteRegDWORD HKCU "${UNINST_REG_KEY}" "NoRepair" 1
	WriteRegDWORD HKCU "${UNINST_REG_KEY}" "EstimatedSize" "$0"
SectionEnd

Section "Raccourci sur le Bureau" SecDesktop
	CreateShortCut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\olbi.ico" 0
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
	!insertmacro MUI_DESCRIPTION_TEXT ${SecCore} "Installe le jeu complet OLBI — La Nuit de 23h42 et ses raccourcis dans le Menu Démarrer."
	!insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} "Ajoute un raccourci OLBI sur votre Bureau Windows."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

; --- Désinstallation ---
Section "Uninstall"
	Delete "$DESKTOP\${APP_NAME}.lnk"
	Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
	Delete "$SMPROGRAMS\${APP_NAME}\Désinstaller ${APP_NAME}.lnk"
	RMDir "$SMPROGRAMS\${APP_NAME}"

	Delete "$INSTDIR\${APP_EXE}"
	Delete "$INSTDIR\olbi.ico"
	Delete "$INSTDIR\Uninstall.exe"
	RMDir "$INSTDIR"

	DeleteRegKey HKCU "${UNINST_REG_KEY}"
SectionEnd
