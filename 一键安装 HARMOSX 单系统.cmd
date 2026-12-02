@echo off
setlocal
set "KIT_DIR=%~dp0"
if "%KIT_DIR:~-1%"=="\" set "KIT_DIR=%KIT_DIR:~0,-1%"

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting Administrator privileges...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$q=[char]34; $d=$env:KIT_DIR; $ps=[IO.Path]::Combine($d,'install-harmosx.ps1'); Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File ' + $q + $ps + $q + ' -KitDir ' + $q + $d + $q)"
    exit /b 0
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%KIT_DIR%\install-harmosx.ps1" -KitDir "%KIT_DIR%"
if %errorlevel% neq 0 (
    echo.
    pause
    exit /b 1
)
exit /b 0
