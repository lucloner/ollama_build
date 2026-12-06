@echo off
REM Compare v0 and v9 submodule commits so the v9 gitlinks can be registered
REM with the same SHAs the directories actually hold.
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build"

echo ============================================================
echo  submodule commit comparison
echo ============================================================
echo.

for %%C in (ollama llama.cpp mlx mlx-c cutlas openblas fmt NVTX cudnn-frontend dlfcn-win32) do (
  set "V0="
  set "V9="
  if exist "%ROOT%\v0\%%C\.git" (
    pushd "%ROOT%\v0\%%C"
    for /f "delims=" %%H in ('git rev-parse HEAD 2^>nul') do set "V0=%%H"
    popd
  )
  if exist "%ROOT%\v9\%%C\.git" (
    pushd "%ROOT%\v9\%%C"
    for /f "delims=" %%H in ('git rev-parse HEAD 2^>nul') do set "V9=%%H"
    popd
  )
  set "SAME=same"
  if not "!V0!"=="!V9!" set "SAME=DIFF"
  echo   %%~C
  echo      v0 !V0!
  echo      v9 !V9!   [!SAME!]
)

echo.
echo === DONE ===
