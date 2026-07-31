@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Restore Windows 24x7 Settings

REM ============================================================================
REM  RESTORE WINDOWS 24x7 SETTINGS
REM
REM  Restores the items changed by Configure_Windows_24x7_Operation.bat:
REM    - Reactivates the original Windows power plan.
REM    - Deletes the temporary 24x7 power plan.
REM    - Restores the backed-up Windows Update policy key when available.
REM    - If no policy existed before, removes the policy values created by the
REM      configuration script.
REM    - Restores hibernation approximately to its detected prior state.
REM ============================================================================

echo.
echo ================================================================
echo   RESTORE WINDOWS 24x7 SETTINGS
echo ================================================================
echo.

net session >nul 2>&1
if not "%errorlevel%"=="0" (
    echo ERROR: Administrator privileges are required.
    echo Right-click this batch file and choose "Run as administrator".
    echo.
    pause
    exit /b 1
)

set "SCRIPT_DIR=%~dp0"
set "BACKUP_DIR=%SCRIPT_DIR%Windows_24x7_Backup"

if not exist "%BACKUP_DIR%" (
    echo ERROR: Backup directory not found:
    echo %BACKUP_DIR%
    echo.
    echo The restore script cannot safely determine the original settings.
    pause
    exit /b 1
)

echo [1/5] Restoring the original power plan...
if exist "%BACKUP_DIR%\Original_Power_Scheme_GUID.txt" (
    set /p ORIGINAL_GUID=<"%BACKUP_DIR%\Original_Power_Scheme_GUID.txt"
    powercfg /setactive !ORIGINAL_GUID! >nul 2>&1
) else (
    echo WARNING: Original power scheme GUID backup was not found.
)

echo [2/5] Removing the temporary 24x7 power plan...
if exist "%BACKUP_DIR%\Created_24x7_Power_Scheme_GUID.txt" (
    set /p NEW_GUID=<"%BACKUP_DIR%\Created_24x7_Power_Scheme_GUID.txt"
    if defined NEW_GUID powercfg /delete !NEW_GUID! >nul 2>&1
)

echo [3/5] Restoring Windows Update policy...
if exist "%BACKUP_DIR%\WindowsUpdatePolicy_Backup.reg" (
    REM Remove the current policy tree first so values introduced by the
    REM configuration script do not remain if they were absent originally.
    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /f >nul 2>&1
    reg import "%BACKUP_DIR%\WindowsUpdatePolicy_Backup.reg" >nul 2>&1
) else (
    REM No backup existed, so remove only the values introduced by this package.
    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v AUOptions /f >nul 2>&1
    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoRebootWithLoggedOnUsers /f >nul 2>&1
    reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v AlwaysAutoRebootAtScheduledTime /f >nul 2>&1
)

echo [4/5] Restoring hibernation state...
if exist "%BACKUP_DIR%\Hibernation_Was_Enabled.txt" (
    powercfg /hibernate on >nul 2>&1
) else (
    powercfg /hibernate off >nul 2>&1
)

echo [5/5] Refreshing Windows policy...
gpupdate /force >nul 2>&1

REM Clear the applied-state marker so the configuration can be applied again.
del /q "%BACKUP_DIR%\Configuration_Applied.txt" >nul 2>&1

echo.
echo ================================================================
echo   RESTORE COMPLETE
echo ================================================================
echo.
echo The original power plan has been reactivated when its backup was
echo available, and the Windows Update policy backup has been restored.
echo.
echo A Windows restart is recommended after restoration.
echo.
pause
endlocal
