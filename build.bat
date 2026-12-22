@echo off
setlocal
set "BDS=G:\Program Files (x86)\Embarcadero\Studio\19.0"
if not exist "%BDS%\bin\dcc32.exe" goto :nodcc
set "PATH=%BDS%\bin;%PATH%"
cd /d "%~dp0"
dcc32.exe -B -Q -NSSystem "TimeClick.dpr" -U"%BDS%\lib\win32\release" -I"%BDS%\include;%BDS%\include\windows"
if errorlevel 1 goto :fail
echo [OK] Build succeeded: %~dp0TimeClick.exe
exit /b 0

:nodcc
echo [ERROR] Delphi 10.2 (dcc32.exe) not found at %BDS%
exit /b 1

:fail
echo [ERROR] Build failed
exit /b 1
