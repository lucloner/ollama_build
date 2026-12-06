@echo off
REM Start v9 ollama serve on 127.0.0.1:11500 (detached, no output redirection -
REM RedirectStandardOutput blocks until the child exits, which never happens
REM for a long-running server).
setlocal

set "OLLAMA=D:\src\ollama_build\v9\out\ollama.exe"

if not exist "%OLLAMA%" (echo ERROR: exe not found & exit /b 1)

netstat -ano | findstr ":11500" | findstr "LISTENING" >nul 2>&1
if not errorlevel 1 (echo ERROR: port 11500 busy & exit /b 1)

echo === launching v9 on 127.0.0.1:11500 ===

powershell -NoProfile -Command ^
  "$env:OLLAMA_HOST='127.0.0.1:11500';" ^
  "$env:OLLAMA_MODELS='D:\ollama\models';" ^
  "$env:OLLAMA_MAX_LOADED_MODELS='1';" ^
  "$env:OLLAMA_KEEP_ALIVE='120s';" ^
  "$p = Start-Process -FilePath '%OLLAMA%' -ArgumentList 'serve' -WindowStyle Hidden -PassThru;" ^
  "Write-Output ('PID=' + $p.Id)"

echo === DONE ===
