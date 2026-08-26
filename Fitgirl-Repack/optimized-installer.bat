@echo off
setlocal enabledelayedexpansion

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo ERROR: Right-click and choose "RUN AS ADMINISTRATOR"
    pause
    exit /b
)

:: ============================================================
:: CONFIG
:: ============================================================
set "SYSTEM_CAP=70"
set "bg_procs=MsMpEng.exe SearchIndexer.exe TiWorker.exe WmiPrvSE.exe TrustedInstaller.exe WerFault.exe wermgr.exe sdkcoreservice.exe Dashost.exe MusNotification.exe MusNotifyIcon.exe SIHClient.exe DeliveryOptimization.exe"

:: ============================================================
:: FIND setup.exe IN SAME FOLDER
:: ============================================================
set "setup_path="
for %%F in ("%~dp0setup.exe") do if exist "%%F" set "setup_path=%%~F"

if "%setup_path%"=="" (
    echo ======================================================
    echo  setup.exe NOT FOUND in this folder:
    echo  %~dp0
    echo.
    echo  Put this bat file in the same folder as setup.exe
    echo ======================================================
    pause
    exit /b
)

echo ======================================================
echo  FITGIRL CPU GUARDIAN - Starting...
echo ======================================================

:: --- 1. POWER CAP ---
set "ORIG_POWER_GUID="
for /f "tokens=4" %%G in ('powercfg /getactivescheme 2^>nul') do set "ORIG_POWER_GUID=%%G"
powercfg -setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX %SYSTEM_CAP% >nul 2>&1
powercfg -setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX %SYSTEM_CAP% >nul 2>&1
powercfg -setactive SCHEME_CURRENT >nul 2>&1

:: --- 2. THROTTLE JUNK ---
for %%B in (%bg_procs%) do (
    for /f "tokens=2 delims=," %%I in ('tasklist /fi "imagename eq %%B" /fo csv /nh 2^>nul') do (
        set "bg_pid=%%~I"
        if not "!bg_pid!"=="" (
            PowerShell -NoProfile -Command "Get-Process -Id !bg_pid! -EA SilentlyContinue | ForEach-Object { $_.ProcessorAffinity = 1; $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Idle }" >nul 2>&1
        )
    )
)

:: --- 3. LAUNCH setup.exe ---
start /affinity 3 /normal "" "%setup_path%"
timeout /t 3 >nul

set "main_pid="
for /f "tokens=2 delims=," %%A in ('tasklist /fi "imagename eq setup.exe" /fo csv /nh 2^>nul') do (
    set "main_pid=%%~A"
)

echo.
echo  Guardian active. setup.exe PID: %main_pid%
echo  CPU cap: %SYSTEM_CAP%%% | Installer: 60%% | Junk: 10%%
echo  Keep this window open.
echo.

:: --- 4. MONITOR LOOP ---
:LOOP

:: Children = BelowNormal + 2 cores (share 60% with setup.exe)
if not "%main_pid%"=="" (
    PowerShell -NoProfile -ExecutionPolicy Bypass -Command ^
        "$mp = %main_pid%; " ^
        "$all = Get-CimInstance Win32_Process -EA SilentlyContinue; " ^
        "$ids = @(); " ^
        "foreach ($p in $all) { if ($p.ParentProcessId -eq $mp) { $ids += $p.ProcessId } }; " ^
        "$ids2 = @($ids); " ^
        "foreach ($c in $ids) { foreach ($p in $all) { if ($p.ParentProcessId -eq $c) { $ids2 += $p.ProcessId } } }; " ^
        "$ids3 = @($ids2); " ^
        "foreach ($c in $ids2) { foreach ($p in $all) { if ($p.ParentProcessId -eq $c) { $ids3 += $p.ProcessId } } }; " ^
        "$allIds = @() + $ids + $ids2 + $ids3; " ^
        "$seen = @{}; " ^
        "foreach ($id in $allIds) { " ^
        "  if ($seen.ContainsKey($id)) { continue } " ^
        "  $seen[$id] = $true; " ^
        "  $proc = Get-Process -Id $id -EA SilentlyContinue; " ^
        "  if ($proc -and $proc.Id -ne %main_pid%) { " ^
        "    try { $proc.ProcessorAffinity = 3 } catch {}; " ^
        "    try { $proc.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch {} " ^
        "  } " ^
        "}"  >nul 2>&1
)

:: setup.exe stays Normal + 2 cores
if not "%main_pid%"=="" (
    PowerShell -NoProfile -Command "Get-Process -Id %main_pid% -EA SilentlyContinue | ForEach-Object { $_.ProcessorAffinity = 3; $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal }" >nul 2>&1
)

:: Re-throttle junk
for %%B in (%bg_procs%) do (
    for /f "tokens=2 delims=," %%I in ('tasklist /fi "imagename eq %%B" /fo csv /nh 2^>nul') do (
        set "bg_pid=%%~I"
        if not "!bg_pid!"=="" (
            PowerShell -NoProfile -Command "Get-Process -Id !bg_pid! -EA SilentlyContinue | ForEach-Object { $_.ProcessorAffinity = 1; $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Idle }" >nul 2>&1
        )
    )
)

:: CPU safety pause
for /f "skip=1" %%L in ('wmic cpu get LoadPercentage 2^>nul') do (
    set "CPU_LOAD=%%L"
    goto :CHECK
)
:CHECK
if defined CPU_LOAD (
    if !CPU_LOAD! GEQ 85 (
        echo   [%time%] CPU at !CPU_LOAD%%% - cooling...
        timeout /t 5 >nul
    )
)

timeout /t 1 >nul

:: Check if setup.exe still running
tasklist /fi "imagename eq setup.exe" 2>nul | find /i "setup.exe" >nul
if !errorlevel! equ 0 goto LOOP

:: --- 5. RESTORE ON EXIT ---
echo.
echo  Installation complete. Restoring...

if not "%ORIG_POWER_GUID%"=="" (
    powercfg /setactive %ORIG_POWER_GUID% >nul 2>&1
) else (
    powercfg -setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100 >nul 2>&1
    powercfg -setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100 >nul 2>&1
    powercfg -setactive SCHEME_CURRENT >nul 2>&1
)

for %%B in (%bg_procs%) do (
    for /f "tokens=2 delims=," %%I in ('tasklist /fi "imagename eq %%B" /fo csv /nh 2^>nul') do (
        set "bg_pid=%%~I"
        if not "!bg_pid!"=="" (
            PowerShell -NoProfile -Command "Get-Process -Id !bg_pid! -EA SilentlyContinue | ForEach-Object { $_.ProcessorAffinity = 15; $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal }" >nul 2>&1
        )
    )
)

echo  Done. All restored.
echo.
timeout /t 3 >nul
exit
