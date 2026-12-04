@echo off
REM Dry-run the start script's preconditions without launching the server.
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v9"
set "OUT=%ROOT%\out"
set "EXE=%OUT%\ollama.exe"
set "MODELS=D:\ollama\models"

echo ============================================================
echo  start_ollama_v9.bat - precondition dry run
echo ============================================================
echo.

echo  [1] payload
if exist "%EXE%" (
  for %%F in ("%EXE%") do echo      OK   %%~zF bytes  %EXE%
) else (
  echo      MISSING %EXE%
  echo      ^-^> build first: %ROOT%\build_ollama_v9.bat
)

echo.
echo  [2] backends
for %%B in (lib\ollama\cuda_v13\ggml-cuda.dll lib\ollama\mlx_cuda_v13\mlxc.dll) do (
  if exist "%OUT%\%%B" (echo      OK   %%B) else (echo      MISSING %%B)
)

echo.
echo  [3] model store
if exist "%MODELS%" (echo      OK   %MODELS%) else (echo      MISSING %MODELS%)

echo.
echo  [4] port 11434
netstat -ano | findstr ":11434" | findstr "LISTENING" >nul 2>&1
if errorlevel 1 (echo      free) else (echo      IN USE - start_ollama_v9.bat will refuse; pass another port)

echo.
echo ============================================================
echo  This was a dry run; nothing was started.
echo ============================================================
echo === DONE ===
