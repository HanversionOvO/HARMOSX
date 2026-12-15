@echo off
setlocal
cd /d "%~dp0"
echo ============================================================
echo   HARMOSX v1.0.1 - Build Oseasy Direct-Install ISO
echo   Output: winpe-HARMOSX-v1.0.1.iso
echo ============================================================
echo.

for %%F in (winpe-iso-prefix.bin payload.bin.001 payload.bin.002 payload.bin.003 payload.bin.004 payload.bin.005 payload.bin.006 payload.bin.007 winpe-iso-suffix.bin) do (
    if not exist "%%F" (
        echo [ERROR] Missing required file: %%F
        echo Please download all v1.0.1 Release files into this folder first.
        echo.
        pause
        exit /b 1
    )
)

echo Merging files into winpe-HARMOSX-v1.0.1.iso (13.55 GB)...
copy /b winpe-iso-prefix.bin+payload.bin.001+payload.bin.002+payload.bin.003+payload.bin.004+payload.bin.005+payload.bin.006+payload.bin.007+winpe-iso-suffix.bin winpe-HARMOSX-v1.0.1.iso
if errorlevel 1 (
    echo [ERROR] Failed to build winpe-HARMOSX-v1.0.1.iso. Check free disk space.
    echo.
    pause
    exit /b 1
)

echo.
echo [OK] winpe-HARMOSX-v1.0.1.iso created successfully!
echo Keep the "winpe" prefix in the filename and import it directly in Oseasy VM.
echo.
pause
