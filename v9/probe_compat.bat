@echo off
REM Confirm the Ollama compat layer is compiled into the deployed llama server.
REM The DLL lives in lib\ollama (not the cuda_v13 subdir).
setlocal

set "DIR=D:\src\ollama_build\v9\out\lib\ollama"
set "DLL=%DIR%\llama-server-impl.dll"

if not exist "%DLL%" (
  echo ERROR: %DLL% not found
  exit /b 1
)

echo ============================================================
echo  compat probe on llama-server-impl.dll
echo ============================================================
for %%F in ("%DLL%") do echo   size: %%~zF bytes
echo.

for %%S in ("gptoss" "gpt-oss" "ollama_compat" "detected Ollama-format") do (
  findstr /C:%%S "%DLL%" >nul 2>&1
  if errorlevel 1 (
    echo   ABSENT   %%S
  ) else (
    echo   PRESENT  %%S
  )
)

echo.
echo === compat object files in build tree ===
dir /b /s "D:\src\ollama_build\v9\ollama\build\llama-server-cuda_v13\*compat*.obj" 2>nul
echo === DONE ===
