@echo off
REM ============================================================================
REM  Start the freshly built ollama v0 from v0\out
REM
REM  Usage:
REM      start_ollama_v0.bat                 serve on 127.0.0.1:11434
REM      start_ollama_v0.bat 11500           serve on a custom port
REM
REM  The payload is self-contained: out\ollama.exe finds its backends in
REM  out\lib\ollama. Nothing outside v0\out (except the model dir) is used.
REM ============================================================================
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v0"
set "OUT=%ROOT%\out"
set "EXE=%OUT%\ollama.exe"
set "MODELS=D:\ollama\models"
set "LOGDIR=%ROOT%\logs"

if not "%~1"=="" (set "PORT=%~1") else (set "PORT=11434")

if not exist "%EXE%" (
  echo ERROR: %EXE% not found
  echo        run build_ollama_v0.bat first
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
  echo            start_ollama_v0.bat 11500
  exit /b 1
)

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

echo ============================================================
echo  ollama v0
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
set "OLLAMA_CLOUD=1"
set "OLLAMA_NO_CLOUD="
set "OLLAMA_HOST=0.0.0.0:11434"
set "OLLAMA_NUM_PARALLEL=1"
set "OLLAMA_FLASH_ATTENTION=1"
set "OLLAMA_KV_CACHE_TYPE=q8_0"
set "OLLAMA_SCHED_SPREAD=1"
set "OLLAMA_CONTEXT_LENGTH=262144"
set "CUDA_DEVICE_MAX_CONNECTIONS=16"

set "OLLAMA_MAX_LOADED_MODELS=2"

set "LLAMA_ARG_UNIFY_KV=1"
set "LLAMA_ARG_KV_UNIFIED=1"
set "LLAMA_ARG_CACHE_IDLE_SLOTS=1"
set "LLAMA_ARG_CACHE_RAM=-1"

@REM  set "LLAMA_ARG_CTX_CHECKPOINTS=64"
@REM  set "LLAMA_ARG_CHECKPOINT_MIN_SPACING_NT=2048"
@REM  set "LLAMA_ARG_SPLIT_MODE=tensor"

@REM  set "OLLAMA_MLX_TENSOR_PARALLEL=2"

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
