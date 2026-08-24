@echo off
title Force Pakistan Time Sync
color 0A

echo ==========================================
echo   Pakistan Time Zone + FORCE TIME SYNC
echo ==========================================
echo.

echo [1/5] Setting Pakistan Standard Time...
tzutil /s "Pakistan Standard Time"

echo [2/5] Stopping Windows Time service...
net stop w32time >nul 2>&1

echo [3/5] Resetting Windows Time configuration...
w32tm /unregister >nul 2>&1
w32tm /register >nul 2>&1

echo [4/5] Configuring NTP servers...
w32tm /config /manualpeerlist:"time.windows.com,0x9 time.nist.gov,0x9 pool.ntp.org,0x9" /syncfromflags:manual /reliable:YES /update

echo Starting Windows Time service...
net start w32time

echo.
echo [5/5] FORCING synchronization...
w32tm /resync /force

echo.
echo ==========================================
echo   RESULT
echo ==========================================
echo.
w32tm /query /status
echo.
echo Time zone:
tzutil /g
echo.
echo Current time:
echo %date% %time%

echo.
pause
