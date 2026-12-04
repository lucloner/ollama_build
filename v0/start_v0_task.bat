@echo off
REM Launch v0 serve fully detached from this shell's process tree using a
REM scheduled task. Start-Process and `start /min` both die with the parent
REM shell in this harness; schtasks runs under the Task Scheduler service.
setlocal

set "OLLAMA=D:\src\ollama_build\v0\out\ollama.exe"
set "LOGDIR=D:\src\ollama_build\v0\logs"
set "RUNNER=%LOGDIR%\run_v0_detached.bat"
set "TASK=ollama-v0-verify"

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

REM Write the wrapper that the task will execute
> "%RUNNER%" echo @echo off
>> "%RUNNER%" echo set "OLLAMA_HOST=127.0.0.1:11500"
>> "%RUNNER%" echo set "OLLAMA_MODELS=D:\ollama\models"
>> "%RUNNER%" echo set "OLLAMA_MAX_LOADED_MODELS=1"
>> "%RUNNER%" echo set "OLLAMA_KEEP_ALIVE=10m"
>> "%RUNNER%" echo "%OLLAMA%" serve ^> "%LOGDIR%\v0_serve.log" 2^>^&1

echo === removing stale task (if any) ===
schtasks /delete /tn "%TASK%" /f >nul 2>&1

echo === creating task ===
schtasks /create /tn "%TASK%" /tr "\"%RUNNER%\"" /sc once /st 00:00 /f
if errorlevel 1 (
  echo ERROR: schtasks create failed
  exit /b 1
)

echo === running task now ===
schtasks /run /tn "%TASK%"
if errorlevel 1 (
  echo ERROR: schtasks run failed
  exit /b 1
)

echo === DONE ===
