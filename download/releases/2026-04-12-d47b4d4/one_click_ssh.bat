@echo off
setlocal EnableExtensions EnableDelayedExpansion
title One-Click SSH Helper

set "SCRIPT_NAME=%~nx0"
set "SCRIPT_PATH=%~f0"
set "SCRIPT_DIR=%~dp0"
set "ORIGINAL_ARGS=%*"
set "LOCAL_SSH_PORT=22"
set "DEFAULT_BRIDGE_PORT=22"
set "DEFAULT_TUNNEL_PORT=22022"
set "DEFAULT_KEY_LOCAL=%SCRIPT_DIR%bridge_key.pem"
set "DEFAULT_KEY_DOWNLOADS=%USERPROFILE%\Downloads\bridge_key.pem"

if "%~1"=="" goto :menu
if /I "%~1"=="local" goto :local_mode
if /I "%~1"=="remote" goto :remote_mode
if /I "%~1"=="info" goto :info_mode
if /I "%~1"=="help" goto :usage
if /I "%~1"=="-h" goto :usage
if /I "%~1"=="--help" goto :usage
goto :usage

:menu
cls
echo.
echo ==============================
echo   One-Click SSH Helper
echo ==============================
echo.
echo 1. Local mode  - enable local SSH and show LAN info
echo 2. Remote mode - keep a reverse tunnel through your bridge server
echo 3. Info mode   - show current SSH client/server status
echo.
choice /c 123 /n /m "Select a mode: "
if errorlevel 3 goto :info_mode
if errorlevel 2 goto :remote_mode
if errorlevel 1 goto :local_mode
goto :usage

:usage
echo.
echo Usage:
echo   %SCRIPT_NAME% local
echo     Enable the local Windows OpenSSH Server and print the SSH details.
echo.
echo   %SCRIPT_NAME% remote [bridge_host] [bridge_user] [bridge_ssh_port] [tunnel_port] [bridge_key_file] [local_login_user]
echo     Prepare local Windows SSH if needed, then connect to your bridge server and keep a reverse tunnel open.
echo.
echo   %SCRIPT_NAME% info
echo     Show the local SSH client path and whether the local SSH server is running.
echo.
echo Remote mode flow:
echo   1. Run "%SCRIPT_NAME% remote" or choose Remote mode from the menu.
echo   2. The helper will prepare local Windows SSH first if it is not ready yet.
echo   3. Enter your bridge server details and keep the window open.
echo.
pause
exit /b 0

:local_mode
call :require_admin local
if errorlevel 1 exit /b 0

echo.
echo ==============================
echo   Local Mode
echo ==============================
echo.

call :prepare_local_server || goto :local_fail
call :print_local_info

echo.
echo Local mode is ready.
echo Next step: rerun the helper and choose Remote mode to create a jump-host tunnel.
pause
exit /b 0

:remote_mode
set "BRIDGE_HOST=%~2"
set "BRIDGE_USER=%~3"
set "BRIDGE_PORT=%~4"
set "TUNNEL_PORT=%~5"
set "BRIDGE_KEY=%~6"
set "LOCAL_LOGIN_USER=%~7"
set "MISSING_KEY="

echo.
echo ==============================
echo   Remote Mode
echo ==============================
echo.

call :ensure_ssh_client || goto :remote_fail
sc query sshd | findstr /I "RUNNING" >nul
if errorlevel 1 (
  echo Local OpenSSH Server is not ready yet.
  echo The helper will prepare it now before creating the reverse tunnel.
  call :require_admin remote
  if errorlevel 1 exit /b 0
)
call :prepare_local_server || goto :remote_fail

if not defined BRIDGE_HOST set /p "BRIDGE_HOST=Bridge host: "
if not defined BRIDGE_HOST goto :remote_fail

if not defined BRIDGE_USER set /p "BRIDGE_USER=Bridge user: "
if not defined BRIDGE_USER goto :remote_fail

if not defined BRIDGE_PORT set /p "BRIDGE_PORT=Bridge SSH port [22]: "
if not defined BRIDGE_PORT set "BRIDGE_PORT=%DEFAULT_BRIDGE_PORT%"

if not defined TUNNEL_PORT set /p "TUNNEL_PORT=Tunnel port on bridge [22022]: "
if not defined TUNNEL_PORT set "TUNNEL_PORT=%DEFAULT_TUNNEL_PORT%"

if not defined LOCAL_LOGIN_USER set "LOCAL_LOGIN_USER=%USERNAME%"
set /p "LOCAL_LOGIN_USER=Local login user [%LOCAL_LOGIN_USER%]: "
if not defined LOCAL_LOGIN_USER set "LOCAL_LOGIN_USER=%USERNAME%"

if not defined BRIDGE_KEY set /p "BRIDGE_KEY=Bridge key file (optional, press Enter to auto-detect): "
call :resolve_bridge_key

echo.
echo Reverse tunnel target:
echo   Bridge host : %BRIDGE_HOST%
echo   Bridge user : %BRIDGE_USER%
echo   Bridge SSH  : %BRIDGE_PORT%
echo   Tunnel port : %TUNNEL_PORT% on 127.0.0.1 of the bridge
echo   Local user  : %LOCAL_LOGIN_USER%
if defined BRIDGE_KEY (
  echo   Bridge key : %BRIDGE_KEY%
) else (
  if defined MISSING_KEY echo   Requested key: %MISSING_KEY%
  echo   Bridge key : SSH agent, default keys, or password prompt
)
echo.
echo Keep this window open while the tunnel is active.
echo From another machine, connect with:
echo   ssh -J %BRIDGE_USER%@%BRIDGE_HOST%:%BRIDGE_PORT% -p %TUNNEL_PORT% %LOCAL_LOGIN_USER%@127.0.0.1
echo.
echo Starting the reverse tunnel...
echo.

if defined BRIDGE_KEY (
  ssh -i "%BRIDGE_KEY%" -o IdentitiesOnly=yes -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -N -T -R 127.0.0.1:%TUNNEL_PORT%:127.0.0.1:%LOCAL_SSH_PORT% -p %BRIDGE_PORT% %BRIDGE_USER%@%BRIDGE_HOST%
) else (
  ssh -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -N -T -R 127.0.0.1:%TUNNEL_PORT%:127.0.0.1:%LOCAL_SSH_PORT% -p %BRIDGE_PORT% %BRIDGE_USER%@%BRIDGE_HOST%
)

set "SSH_EXIT=%ERRORLEVEL%"
echo.
echo Remote mode ended with exit code %SSH_EXIT%.
pause
exit /b %SSH_EXIT%

:info_mode
echo.
echo ==============================
echo   Info Mode
echo ==============================
echo.

call :ensure_ssh_client || goto :info_fail
call :print_client_info
call :print_server_status
call :print_bridge_key_status
echo.
pause
exit /b 0

:require_admin
set "ADMIN_MODE=%~1"
set "RELAUNCH_ARGS=%ADMIN_MODE%"
if defined ORIGINAL_ARGS set "RELAUNCH_ARGS=%ORIGINAL_ARGS%"
net session >nul 2>&1
if %ERRORLEVEL%==0 exit /b 0
echo Requesting administrator permission for %ADMIN_MODE% mode...
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Start-Process -FilePath '%SCRIPT_PATH%' -ArgumentList '%RELAUNCH_ARGS%' -Verb RunAs -Wait } catch { exit 1 }"
if errorlevel 1 echo Administrator permission was not granted or the elevated launch failed.
exit /b 1

:ensure_ssh_client
where ssh >nul 2>&1
if errorlevel 1 (
  echo [ERROR] ssh.exe was not found in PATH.
  echo Turn on the Windows OpenSSH Client feature and try again.
  exit /b 1
)
exit /b 0

:ensure_local_server_ready
sc query sshd >nul 2>&1
if errorlevel 1 (
  echo [ERROR] The local OpenSSH Server is not installed.
  echo Rerun the helper and choose Local mode as administrator.
  exit /b 1
)

sc query sshd | findstr /I "RUNNING" >nul
if errorlevel 1 (
  echo [ERROR] The local OpenSSH Server service is not running.
  echo Rerun the helper and choose Local mode as administrator.
  exit /b 1
)

call :is_local_port_listening
if errorlevel 1 (
  echo [ERROR] sshd is running but TCP %LOCAL_SSH_PORT% is not listening.
  echo Check %ProgramData%\ssh\sshd_config and try local mode again.
  exit /b 1
)
exit /b 0

:prepare_local_server
call :ensure_ssh_client || exit /b 1

call :ensure_local_server_ready >nul 2>&1
if %ERRORLEVEL%==0 (
  echo [OK] Local OpenSSH Server is already running on TCP %LOCAL_SSH_PORT%.
  exit /b 0
)

echo [SETUP] Preparing local Windows SSH...
call :ensure_openssh_server || exit /b 1
call :ensure_host_keys || exit /b 1
call :set_service_auto || exit /b 1
call :start_service || exit /b 1
call :ensure_firewall || exit /b 1
call :ensure_local_server_ready || exit /b 1
echo [OK] Local OpenSSH Server is ready on TCP %LOCAL_SSH_PORT%.
exit /b 0

:ensure_openssh_server
sc query sshd >nul 2>&1
if %ERRORLEVEL%==0 (
  echo [OK] OpenSSH Server is already installed.
  exit /b 0
)

echo [INFO] Installing OpenSSH Server...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$cap = Get-WindowsCapability -Online | Where-Object Name -like 'OpenSSH.Server*' | Select-Object -First 1; if (-not $cap) { exit 2 }; if ($cap.State -ne 'Installed') { Add-WindowsCapability -Online -Name $cap.Name | Out-Null }"
if errorlevel 1 (
  echo [ERROR] Failed to install OpenSSH Server.
  exit /b 1
)

sc query sshd >nul 2>&1
if %ERRORLEVEL% neq 0 (
  echo [ERROR] OpenSSH Server still does not appear to be installed.
  exit /b 1
)

echo [OK] OpenSSH Server is installed.
exit /b 0

:ensure_host_keys
if exist "%ProgramData%\ssh\ssh_host_ed25519_key" (
  echo [OK] Host keys already exist.
  exit /b 0
)

where ssh-keygen >nul 2>&1
if errorlevel 1 (
  echo [WARN] ssh-keygen was not found. Skipping host key generation.
  exit /b 0
)

echo [INFO] Generating host keys...
ssh-keygen -A >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Failed to generate host keys.
  exit /b 1
)

echo [OK] Host keys are ready.
exit /b 0

:set_service_auto
sc config sshd start= auto >nul
if errorlevel 1 (
  echo [ERROR] Failed to set sshd startup type.
  exit /b 1
)
echo [OK] sshd startup type is Automatic.
exit /b 0

:start_service
sc query sshd | findstr /I "RUNNING" >nul
if %ERRORLEVEL%==0 (
  call :is_local_port_listening
  if %ERRORLEVEL%==0 (
    echo [OK] sshd service is already running.
    exit /b 0
  )
  echo [WARN] sshd service is running but not listening on TCP %LOCAL_SSH_PORT%.
  echo [INFO] Restarting sshd service...
  net stop sshd >nul 2>&1
  timeout /t 1 /nobreak >nul
)

echo [INFO] Starting sshd service...
net start sshd >nul 2>&1
if errorlevel 1 sc start sshd >nul 2>&1

sc query sshd | findstr /I "RUNNING" >nul
if errorlevel 1 (
  echo [ERROR] sshd service failed to start.
  exit /b 1
)

echo [OK] sshd service is running.
exit /b 0

:is_local_port_listening
powershell -NoProfile -ExecutionPolicy Bypass -Command "$conn = Get-NetTCPConnection -State Listen -LocalPort %LOCAL_SSH_PORT% -ErrorAction SilentlyContinue | Select-Object -First 1; if ($conn) { exit 0 } else { exit 1 }" >nul 2>&1
if not errorlevel 1 exit /b 0
netstat -ano | findstr /R /C:":%LOCAL_SSH_PORT% .*LISTENING" >nul
if not errorlevel 1 exit /b 0
exit /b 1

:ensure_firewall
netsh advfirewall firewall delete rule name="One-Click SSH Local Server" >nul 2>&1
netsh advfirewall firewall add rule name="One-Click SSH Local Server" dir=in action=allow protocol=TCP localport=%LOCAL_SSH_PORT% >nul
if errorlevel 1 (
  echo [WARN] Could not create the firewall rule automatically.
  exit /b 0
)
echo [OK] Firewall rule is open on TCP %LOCAL_SSH_PORT%.
exit /b 0

:print_local_info
echo.
echo ===== LOCAL SSH INFO =====
echo Computer   : %COMPUTERNAME%
echo User       : %USERNAME%
echo Port       : %LOCAL_SSH_PORT%
echo Service    : sshd
echo Config     : %ProgramData%\ssh\sshd_config
echo.
echo IPv4 addresses:
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -ne '127.0.0.1' -and $_.IPAddress -notlike '169.254*' } | Select-Object -ExpandProperty IPAddress -Unique; if ($ips) { $ips | ForEach-Object { Write-Host ('  - ' + $_) } } else { Write-Host '  - No IPv4 address found' }"
echo.
echo Local network example:
echo   ssh %USERNAME%@YOUR_LOCAL_IP -p %LOCAL_SSH_PORT%
exit /b 0

:print_client_info
set "SSH_VERSION="
set "SSH_PATH="
for /f "delims=" %%A in ('ssh -V 2^>^&1') do set "SSH_VERSION=%%A"
for /f "delims=" %%A in ('where ssh') do if not defined SSH_PATH set "SSH_PATH=%%A"
echo SSH client : %SSH_PATH%
echo Version    : %SSH_VERSION%
exit /b 0

:print_server_status
echo.
echo ===== LOCAL SSH CHECKS =====
sc query sshd >nul 2>&1
if errorlevel 1 (
  echo SSH server : not installed
  echo Next step  : rerun the helper and choose Local mode as administrator
  exit /b 0
)
sc query sshd | findstr /I "RUNNING" >nul
if errorlevel 1 (
  echo SSH server : installed but not running
  echo Next step  : rerun the helper and choose Local mode as administrator
  exit /b 0
)
call :is_local_port_listening
if errorlevel 1 (
  echo SSH server : service is running but TCP %LOCAL_SSH_PORT% is not listening
  echo Next step  : rerun the helper and choose Local mode as administrator
  exit /b 0
)
echo SSH server : listening on TCP %LOCAL_SSH_PORT%
echo IPv4 addresses:
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -ne '127.0.0.1' -and $_.IPAddress -notlike '169.254*' } | Select-Object -ExpandProperty IPAddress -Unique; if ($ips) { $ips | ForEach-Object { Write-Host ('  - ' + $_) } } else { Write-Host '  - No IPv4 address found' }"
echo Ready for  : Remote mode
exit /b 0

:print_bridge_key_status
echo.
echo ===== BRIDGE KEY CHECK =====
if exist "%DEFAULT_KEY_LOCAL%" (
  echo Bridge key : auto-detected at %DEFAULT_KEY_LOCAL%
  exit /b 0
)
if exist "%DEFAULT_KEY_DOWNLOADS%" (
  echo Bridge key : auto-detected at %DEFAULT_KEY_DOWNLOADS%
  exit /b 0
)
echo Bridge key : not auto-detected
echo              Put bridge_key.pem next to the bat file or in Downloads if needed.
exit /b 0

:resolve_bridge_key
if defined BRIDGE_KEY (
  if exist "%BRIDGE_KEY%" exit /b 0
  set "MISSING_KEY=%BRIDGE_KEY%"
  set "BRIDGE_KEY="
)
if exist "%DEFAULT_KEY_LOCAL%" (
  set "BRIDGE_KEY=%DEFAULT_KEY_LOCAL%"
  exit /b 0
)
if exist "%DEFAULT_KEY_DOWNLOADS%" (
  set "BRIDGE_KEY=%DEFAULT_KEY_DOWNLOADS%"
  exit /b 0
)
exit /b 0

:local_fail
echo.
echo Local mode did not complete.
pause
exit /b 1

:remote_fail
echo.
echo Remote mode did not complete.
pause
exit /b 1

:info_fail
echo.
echo Info mode did not complete.
pause
exit /b 1
