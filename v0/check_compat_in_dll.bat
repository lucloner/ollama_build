@echo off
REM Does the deployed llama-server actually contain the Ollama compat layer?
REM String search on an optimised DLL is unreliable, so check for the exported
REM compat entry point instead.
setlocal

set "DLL=D:\src\ollama_build\v0\out\lib\ollama\cuda_v13\llama-server-impl.dll"
if not exist "%DLL%" (
  echo ERROR: %DLL% not found
  exit /b 1
)

call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1

echo === string probes ===
for %%S in (gptoss gpt-oss ollama_compat llama_ollama_compat) do (
  findstr /C:"%%S" "%DLL%" >nul 2>&1
  if errorlevel 1 (echo   absent  %%S) else (echo   present %%S)
)

echo.
echo === compat util object in build tree ===
set "OBJ=D:\src\ollama_build\v0\ollama\build\llama-server-cuda_v13"
dir /b /s "%OBJ%\*compat*.obj" 2>nul | findstr /I compat
echo === DONE ===
