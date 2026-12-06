@echo off
REM Register the v9 submodule gitlinks so they match v0 exactly.
REM `git add` on a submodule path records the SHA the working tree holds, so no
REM explicit SHA is needed - the comparison already proved v0 == v9 for all ten.
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build"
cd /d "%ROOT%"

echo ============================================================
echo  registering v9 submodule gitlinks
echo ============================================================
echo.

for %%C in (ollama llama.cpp mlx mlx-c cutlas openblas fmt NVTX cudnn-frontend dlfcn-win32) do (
  if exist "%ROOT%\v9\%%C\.git" (
    git add "v9/%%C" 2>nul
    if errorlevel 1 (
      echo   FAIL v9/%%C
    ) else (
      echo   OK   v9/%%C
    )
  ) else (
    echo   SKIP v9/%%C - not a git repo
  )
)

echo.
echo === DONE ===
