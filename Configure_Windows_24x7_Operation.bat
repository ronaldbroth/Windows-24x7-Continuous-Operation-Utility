@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Configure Windows for 24x7 Continuous Operation

REM ============================================================================
REM  CONFIGURE WINDOWS FOR 24x7 CONTINUOUS OPERATION
REM
REM  Purpose:
REM    Configure a Windows PC intended to run an application continuously.
REM
REM  This script:
REM    1. Requires Administrator privileges.
REM    2. Backs up the existing Windows Update policy registry key.
REM    3. Saves the currently active power plan GUID.
REM    4. Duplicates the current power plan and modifies ONLY the duplicate.
REM    5. Disables automatic sleep on AC and battery power.
REM    6. Disables hibernation.
REM    7. Configures Windows Update to install scheduled updates but NOT
REM       automatically reboot while a user is logged on.
REM    8. Disables the legacy "always auto reboot at scheduled time" policy.
REM    9. Forces Group Policy refresh.
REM
REM  IMPORTANT:
REM    - Windows security updates are NOT disabled.
REM    - A user should remain logged on for the no-auto-reboot policy to apply.
REM    - Planned maintenance restarts are still recommended.
REM    - Run Restore_Windows_24x7_Settings.bat to undo the changes made here.
REM ============================================================================

echo.
echo ================================================================
echo   WINDOWS 24x7 CONTINUOUS OPERATION CONFIGURATION
echo ================================================================
echo.

REM ----- Verify Administrator privileges --------------------------------------
net session >nul 2>&1
if not "%errorlevel%"=="0" (
    echo ERROR: Administrator privileges are required.
    echo.
    echo Right-click this batch file and choose "Run as administrator".
    echo.
    pause
    exit /b 1
)

REM ----- Create a local backup directory beside this script -------------------
set "SCRIPT_DIR=%~dp0"
set "BACKUP_DIR=%SCRIPT_DIR%Windows_24x7_Backup"
if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

REM Prevent a second configuration run from overwriting the original restore data.
if exist "%BACKUP_DIR%\Configuration_Applied.txt" (
    echo ERROR: This configuration appears to have already been applied.
    echo.
    echo To protect the original backup, this script will not run again now.
    echo Run Restore_Windows_24x7_Settings.bat first if you want to reapply it.
    echo.
    pause
    exit /b 1
)

echo [1/8] Backing up Windows Update policy registry settings...
reg export "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" "%BACKUP_DIR%\WindowsUpdatePolicy_Backup.reg" /y >nul 2>&1
if errorlevel 1 (
    echo       No existing Windows Update policy key was found, or it could not
    echo       be exported. A marker file will record that state.
    >"%BACKUP_DIR%\No_Preexisting_WindowsUpdate_Policy.txt" echo No preexisting Windows Update policy key was exported.
) else (
    if exist "%BACKUP_DIR%\No_Preexisting_WindowsUpdate_Policy.txt" del /q "%BACKUP_DIR%\No_Preexisting_WindowsUpdate_Policy.txt" >nul 2>&1
)

REM ----- Record and duplicate the currently active power plan -----------------
echo [2/8] Saving the current power plan...
for /f "tokens=4" %%G in ('powercfg /getactivescheme') do set "ORIGINAL_GUID=%%G"
if not defined ORIGINAL_GUID (
    echo ERROR: Could not determine the active Windows power plan.
    pause
    exit /b 1
)
>"%BACKUP_DIR%\Original_Power_Scheme_GUID.txt" echo %ORIGINAL_GUID%

echo [3/8] Creating a dedicated 24x7 power plan...
for /f "tokens=4" %%G in ('powercfg /duplicatescheme %ORIGINAL_GUID%') do set "NEW_GUID=%%G"
if not defined NEW_GUID (
    echo ERROR: Could not duplicate the active Windows power plan.
    pause
    exit /b 1
)
>"%BACKUP_DIR%\Created_24x7_Power_Scheme_GUID.txt" echo %NEW_GUID%

powercfg /changename %NEW_GUID% "24x7 Continuous Operation" "Created by Configure_Windows_24x7_Operation.bat"
powercfg /setactive %NEW_GUID%

REM ----- Disable automatic sleep in the dedicated plan ------------------------
echo [4/8] Disabling automatic sleep...
powercfg /change standby-timeout-ac 0
powercfg /change standby-timeout-dc 0
powercfg /change hibernate-timeout-ac 0
powercfg /change hibernate-timeout-dc 0

REM ----- Save hibernation state marker, then disable it ------------------------
REM Exact prior hibernation state is not exposed as one simple command-line flag.
REM We record whether a hiberfil.sys existed, which is a practical state marker.
del /q "%BACKUP_DIR%\Hibernation_Was_Enabled.txt" "%BACKUP_DIR%\Hibernation_Was_Disabled.txt" >nul 2>&1
if exist "%SystemDrive%\hiberfil.sys" (
    >"%BACKUP_DIR%\Hibernation_Was_Enabled.txt" echo Hibernation appeared to be enabled before configuration.
) else (
    >"%BACKUP_DIR%\Hibernation_Was_Disabled.txt" echo Hibernation appeared to be disabled before configuration.
)

echo [5/8] Disabling hibernation...
powercfg /hibernate off

REM ----- Configure Windows Update policy --------------------------------------
echo [6/8] Configuring Windows Update restart behavior...
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /f >nul

REM AUOptions=4 is required for the documented NoAutoRebootWithLoggedOnUsers
REM restart-control behavior.
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" ^
    /v AUOptions /t REG_DWORD /d 4 /f >nul

REM Do not automatically reboot when a user is logged on.
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" ^
    /v NoAutoRebootWithLoggedOnUsers /t REG_DWORD /d 1 /f >nul

REM Explicitly disable the legacy forced scheduled reboot policy.
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" ^
    /v AlwaysAutoRebootAtScheduledTime /t REG_DWORD /d 0 /f >nul

REM Do not configure aggressive restart deadlines in this package.
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" ^
    /v SetComplianceDeadline /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" ^
    /v ConfigureDeadlineForQualityUpdates /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" ^
    /v ConfigureDeadlineGracePeriod /f >nul 2>&1

echo [7/8] Refreshing Windows policy...
gpupdate /force >nul 2>&1

REM ----- Display verification -------------------------------------------------
echo [8/8] Verifying key settings...
echo.
echo Active power plan:
powercfg /getactivescheme
echo.
echo Windows Update policy values:
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v AUOptions
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v NoAutoRebootWithLoggedOnUsers
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" /v AlwaysAutoRebootAtScheduledTime
echo.

>"%BACKUP_DIR%\Configuration_Applied.txt" echo Configuration is currently applied.

echo ================================================================
echo   CONFIGURATION COMPLETE
echo ================================================================
echo.
echo Windows is now configured for continuous 24x7 application use:
echo   - Automatic sleep disabled
echo   - Hibernation disabled
echo   - Windows Update remains enabled
echo   - Automatic update reboot blocked while a user is logged on
echo   - Original power plan and policy backup saved in:
echo     %BACKUP_DIR%
echo.
echo IMPORTANT:
echo   Keep a user logged on for the no-auto-reboot policy to apply.
echo   Perform planned maintenance restarts periodically.
echo.
echo To undo these changes, run:
echo   Restore_Windows_24x7_Settings.bat
echo as Administrator.
echo.
pause
endlocal
