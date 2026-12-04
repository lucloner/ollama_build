@echo off
REM Identify the ollama process listening on 11434 and its exe path.
setlocal

echo === who owns 11434 ===
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":11434" ^| findstr "LISTENING"') do (
  echo   PID=%%P
  for /f "tokens=2 delims=," %%X in ('tasklist /FI "PID eq %%P" /FO CSV /NH') do (
    echo   NAME=%%~X
  )
)

echo.
echo === candidate exe paths ===
if exist "D:\src\ollama_build\v9\out\ollama.exe" echo   D:\src\ollama_build\v9\out\ollama.exe
if exist "D:\Model\ollama_opt_v9\ollama.exe" echo   D:\Model\ollama_opt_v9\ollama.exe

echo.
echo === API version of running instance ===
curl -s -m 5 http://127.0.0.1:11434/api/version
echo.
echo === DONE ===
