@echo off
setlocal

set "SOURCE_DIR=%~dp0Portable\x64"
set "DEST_DIR=%TEMP%\Stellar Converter for OST"

if exist "%DEST_DIR%" rmdir /s /q "%DEST_DIR%"

robocopy "%SOURCE_DIR%" "%DEST_DIR%" /E
if %ERRORLEVEL% GEQ 8 (
    echo Copy failed.
    echo Run Update-Tool.cmd to download it, or check the app's folder.
    pause
    exit /b 1
)
rem (nothing to copy: eg. it hasn't been downloaded yet)
if not exist "%DEST_DIR%\StellarPhoenixOutlookPstRepair.exe" (
    echo Couldn't find "%SOURCE_DIR%\StellarPhoenixOutlookPstRepair.exe"
    echo Run Update-Tool.cmd to download it, or check the app's folder.
    pause
    exit /b 1
)

start "" "%DEST_DIR%\StellarPhoenixOutlookPstRepair.exe"

endlocal