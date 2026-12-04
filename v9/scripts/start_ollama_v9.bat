@echo off
REM ============================================================================
REM  Start the freshly built ollama v9 from v9\out
REM
REM  Usage:
REM      start_ollama_v9.bat                 serve on 127.0.0.1:11434
REM      start_ollama_v9.bat 11500           serve on a custom port
REM
REM  The payload is self-contained: out\ollama.exe finds its backends in
REM  out\lib\ollama. Nothing outside v9\out (except the model dir) is used.
REM ============================================================================
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v9"
set "OUT=%ROOT%\out"
set "EXE=%OUT%\ollama.exe"
set "MODELS=D:\ollama\models"
set "LOGDIR=%ROOT%\logs"

if not "%~1"=="" (set "PORT=%~1") else (set "PORT=11434")

if not exist "%EXE%" (
  echo ERROR: %EXE% not found
  echo        run build_ollama_v9.bat first
  exit /b 1
)
if not exist "%MODELS%" (
  echo ERROR: model directory not found: %MODELS%
  echo        set OLLAMA_MODELS below if your models live elsewhere
  exit /b 1
)

netstat -ano | findstr ":%PORT%" | findstr "LISTENING" >nul 2>&1
if not errorlevel 1 (
  echo ERROR: port %PORT% is already in use
  echo        stop the other instance, or pass a different port:
  echo            start_ollama_v9.bat 11500
  exit /b 1
)

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

echo ============================================================
echo  ollama v9
echo ============================================================
echo   exe    : %EXE%
echo   models : %MODELS%
echo   listen : 127.0.0.1:%PORT%
echo   log    : %LOGDIR%\serve_%PORT%.log
echo.
echo   Press Ctrl+C to stop.
echo ============================================================
echo.

REM Keep the two backends discoverable and point at the shared model store.
set "OLLAMA_HOST=127.0.0.1:%PORT%"
set "OLLAMA_MODELS=%MODELS%"
set "OLLAMA_KEEP_ALIVE=10m"

REM Run in the foreground so Ctrl+C stops it and any startup error is visible.
REM Output is teed to a log without a pipeline, so Ctrl+C still reaches the
REM child process and shuts it down cleanly.
"%EXE%" serve > "%LOGDIR%\serve_%PORT%.log" 2>&1
set "RC=%errorlevel%"

echo.
echo ollama serve exited with code %RC%
echo log: %LOGDIR%\serve_%PORT%.log

endlocal
exit /b %RC%
