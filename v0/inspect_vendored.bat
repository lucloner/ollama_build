@echo off
REM Inspect the vendored copies under D:\src\ollama_build\v0
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v0"

echo ============================================================
echo  vendored component status
echo ============================================================
echo.

for %%C in (ollama llama.cpp mlx mlx-c cutlas openblas fmt NVTX cudnn-frontend dlfcn-win32) do (
  if not exist "%ROOT%\%%C" (
    echo   %%~C   MISSING
  ) else if not exist "%ROOT%\%%C\.git" (
    echo   %%~C   no .git
  ) else (
    pushd "%ROOT%\%%C"
    set "DSC="
    for /f "delims=" %%D in ('git describe --tags --always 2^>nul') do set "DSC=%%D"
    set "BR="
    for /f "delims=" %%B in ('git rev-parse --abbrev-ref HEAD 2^>nul') do set "BR=%%B"
    set "N=0"
    for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a N+=1
    echo   %%~C   !DSC!   branch=!BR!   changes=!N!
    popd
  )
)

echo.
echo ============================================================
echo  non-git items
echo ============================================================
for %%C in (json cccl) do (
  if exist "%ROOT%\%%C" (echo   %%~C   present) else (echo   %%~C   MISSING)
)
echo.
echo === DONE ===
