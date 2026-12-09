Unicode true
!include "LogicLib.nsh"
!include "x64.nsh"
Name "Window Weather"
OutFile "../dist/WindowWeather-1.0.0-Windows-Setup.exe"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\Window Weather"
Page instfiles
UninstPage uninstConfirm
UninstPage instfiles
Section
  SetOutPath "$INSTDIR"
  ${If} ${IsNativeARM64}
    File /oname=WindowWeather.exe "../build/arm64.exe"
  ${ElseIf} ${RunningX64}
    File /oname=WindowWeather.exe "../build/x64.exe"
  ${Else}
    File /oname=WindowWeather.exe "../build/x86.exe"
  ${EndIf}
  File /oname=Browser.html "../docs/index.html"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Window Weather.lnk" "$INSTDIR\WindowWeather.exe"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\WindowWeather" "DisplayName" "Window Weather"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\WindowWeather" "DisplayVersion" "1.0.0"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\WindowWeather" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd
Section "Uninstall"
  Delete "$SMPROGRAMS\Window Weather.lnk"
  Delete "$INSTDIR\WindowWeather.exe"
  Delete "$INSTDIR\Browser.html"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\WindowWeather"
SectionEnd
