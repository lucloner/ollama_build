@echo off
REM Stop the v0 verification instance (11500) and remove its scheduled task.
REM The production v9.3 instance on 11434 is left untouched.
setlocal

set "TASK=ollama-v0-verify"

echo === stopping scheduled task ===
schtasks /end /tn "%TASK%" >nul 2>&1
schtasks /delete /tn "%TASK%" /f >nul 2>&1
echo   task removed

echo === stopping v0 process on 11500 ===
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":11500" ^| findstr "LISTENING"') do (
  echo   killing PID %%P
  taskkill /PID %%P /F >nul 2>&1
)

echo === remaining ollama processes ===
tasklist | findstr /I "ollama.exe"
echo === DONE ===
