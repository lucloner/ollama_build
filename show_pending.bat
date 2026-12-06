@echo off
REM Show exactly which vendored submodules have pending changes, so each can be
REM committed on its own before the outer repo is committed.
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v0"

echo ============================================================
echo  pending changes per submodule
echo ============================================================
echo.

for %%C in (ollama llama.cpp mlx mlx-c cutlas openblas fmt NVTX cudnn-frontend dlfcn-win32) do (
  if exist "%ROOT%\%%C\.git" (
    pushd "%ROOT%\%%C"
    set "N=0"
    for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a N+=1
    if "!N!"=="0" (
      echo   [clean]   %%~C
    ) else (
      set "BR="
      for /f "delims=" %%B in ('git rev-parse --abbrev-ref HEAD 2^>nul') do set "BR=%%B"
      echo   [DIRTY !N!] %%~C   branch=!BR!
      for /f "delims=" %%L in ('git status --porcelain 2^>nul') do echo              %%L
    )
    popd
  )
)

echo.
echo ============================================================
echo  outer repo D:\src\ollama_build\v0
echo ============================================================
pushd "%ROOT%"
git rev-parse --verify HEAD >nul 2>&1
if errorlevel 1 (echo   no commits yet) else (echo   has commits)
echo   -- remotes --
git remote -v 2>nul
echo   -- untracked/ignored summary --
set "T=0"
for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a T+=1
echo   entries: !T!
popd
echo === DONE ===
