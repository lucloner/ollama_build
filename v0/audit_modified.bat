@echo off
REM Report which of the 12 build components have local modifications.
setlocal EnableDelayedExpansion

echo ============================================================
echo  Modified components audit
echo ============================================================
echo.

for %%C in (ollama llama.cpp mlx mlx-c cutlas openblas fmt NVTX cudnn-frontend dlfcn-win32) do (
  if exist "D:\src\%%C\.git" (
    pushd "D:\src\%%C"
    set "BRANCH="
    for /f "delims=" %%B in ('git rev-parse --abbrev-ref HEAD 2^>nul') do set "BRANCH=%%B"
    set "N=0"
    for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a N+=1
    set "DESC="
    for /f "delims=" %%D in ('git describe --tags --always 2^>nul') do set "DESC=%%D"
    echo   %%C
    echo     branch : !BRANCH!
    echo     head   : !DESC!
    echo     changes: !N!
    if not "!N!"=="0" (
      for /f "delims=" %%L in ('git status --porcelain 2^>nul') do echo       %%L
    )
    popd
  ) else (
    if exist "D:\src\%%C" (
      echo   %%C
      echo     not a git repo ^(extracted archive^)
    ) else (
      echo   %%C
      echo     MISSING
    )
  )
  echo.
)

echo === DONE ===
