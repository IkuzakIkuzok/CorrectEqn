@echo off
setlocal
rem Installs CorrectEqn (spec 20261209-release-packaging).
rem ClickOnce upgrades an add-in only from the location it was first installed from, so the package is first copied
rem to a fixed folder and always installed from there, wherever the zip was extracted.
rem Keep this file ASCII-only: cmd.exe misreads batch files with multi-byte text when the code page is UTF-8.

set "SOURCE=%~dp0app"
set "TARGET=%LOCALAPPDATA%\CorrectEqn\app"
set "RESULT=1"

if not exist "%SOURCE%\setup.exe" goto missing_source

echo Installing CorrectEqn...
echo Copying the installation files to %TARGET%
robocopy "%SOURCE%" "%TARGET%" /MIR /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
set "COPY_EXIT=%ERRORLEVEL%"
rem robocopy exit codes 0-7 mean success.
if %COPY_EXIT% GEQ 8 goto copy_failed

rem Files extracted from a downloaded zip carry the mark of the web (Zone.Identifier). Office treats such an add-in
rem as coming from the internet zone and refuses a self-signed one without asking, so remove the mark from the copy.
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath $env:TARGET -Recurse -File | Unblock-File"
if errorlevel 1 goto unblock_failed

echo Starting setup. If asked whether to install from an unknown publisher, choose Install.
start "" /wait "%TARGET%\setup.exe"
set "SETUP_EXIT=%ERRORLEVEL%"
if not "%SETUP_EXIT%"=="0" goto setup_failed

echo CorrectEqn was installed. If Word is running, restart it to use the add-in.
set "RESULT=0"
goto end

:missing_source
echo The installation files (the "app" folder) were not found next to install.cmd.
echo Extract the whole zip file first, then run install.cmd in the extracted folder.
goto end

:copy_failed
echo Copying the installation files failed (robocopy exit code %COPY_EXIT%).
goto end

:unblock_failed
echo Removing the download mark from the installation files failed.
echo Unblock the zip file (Properties, General tab, Unblock), extract it again, and run install.cmd again.
goto end

:setup_failed
echo Setup failed or was canceled (setup.exe exit code %SETUP_EXIT%).
goto end

:end
echo.
pause
exit /b %RESULT%
