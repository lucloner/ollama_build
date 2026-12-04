@echo off
REM Sanity-check that the build scripts target v9\out and the start script
REM agrees with them. Read-only.
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v9"
set "FAIL=0"

echo ============================================================
echo  path consistency check
echo ============================================================
echo.

call :expect "build_ollama_v9.bat"     "set ""DEPLOY=%%ROOT%%\out"""
call :expect "rebuild_llama_compat.bat" "set ""DEPLOY=%%ROOT%%\out"""

echo.
echo  start script
if exist "%ROOT%\scripts\start_ollama_v9.bat" (
  echo    OK   scripts\start_ollama_v9.bat
) else (
  echo    FAIL scripts\start_ollama_v9.bat missing
  set FAIL=1
)

echo.
echo  .gitignore covers v9/out
findstr /C:"v9/out/" "D:\src\ollama_build\.gitignore" >nul 2>&1
if errorlevel 1 (echo    FAIL v9/out/ not ignored & set FAIL=1) else (echo    OK   v9/out/ ignored)

echo.
echo ============================================================
if "!FAIL!"=="1" (echo  INCONSISTENT) else (echo  CONSISTENT)
echo ============================================================
echo === DONE ===
exit /b %FAIL%


:expect
findstr /C:%~2 "%ROOT%\%~1" >nul 2>&1
if errorlevel 1 (
  echo    FAIL %~1 does not set DEPLOY to %%ROOT%%\out
  set FAIL=1
) else (
  echo    OK   %~1 -^> %%ROOT%%\out
)
exit /b 0
