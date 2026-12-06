@echo off
REM Check whether any ollama/llama-server process is still running, and which
REM ports are listening. Precise, minimal output.
setlocal EnableDelayedExpansion

echo ============================================================
echo  ollama process check
echo ============================================================

set "COUNT=0"
for /f "skip=3 tokens=1,2" %%A in ('tasklist /NH') do (
  if /I "%%A"=="ollama.exe" (
    echo   RUNNING  %%A  PID=%%B
    set /a COUNT+=1
  )
  if /I "%%A"=="llama-server.exe" (
    echo   RUNNING  %%A  PID=%%B
    set /a COUNT+=1
  )
)

echo.
if "!COUNT!"=="0" (
  echo   no ollama/llama-server processes
) else (
  echo   total: !COUNT!
)

echo.
echo ============================================================
echo  listening ports 11434 / 11500
echo ============================================================
set "PORTED=0"
for /f "tokens=1,2,5" %%A in ('netstat -ano ^| findstr "LISTENING"') do (
  echo %%B | findstr /C:":11434" >nul && (
    echo   %%B  PID=%%C
    set PORTED=1
  )
  echo %%B | findstr /C:":11500" >nul && (
    echo   %%B  PID=%%C
    set PORTED=1
  )
)
if "!PORTED!"=="0" echo   neither port is listening

echo.
echo ============================================================
echo  scheduled task
echo ============================================================
schtasks /query /tn "ollama-v0-verify" >nul 2>&1
if errorlevel 1 (echo   task absent) else (echo   task PRESENT)

echo === DONE ===
