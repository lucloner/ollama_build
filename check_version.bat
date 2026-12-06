@echo off
REM Confirm the version string is actually embedded in the deployed binary,
REM and show how `ollama --version` really behaves in this build.
setlocal

set "EXE=D:\src\ollama_build\v9\out\ollama.exe"

echo === searching binary for version string ===
findstr /C:"0.40.20-rc1-7-g83931ae-dirty" "%EXE%" >nul 2>&1
if errorlevel 1 (
  echo   NOT FOUND in binary
) else (
  echo   FOUND: 0.40.20-rc1-7-g83931ae-dirty
)

echo.
echo === what --version prints (first 3 lines) ===
"%EXE%" --version 2>&1 | more +0 | findstr /N "." | findstr /B "1: 2: 3:"

echo.
echo === where the version is surfaced in cmd.go ===
echo   cmd/cmd.go:2409  compares serverVersion with version.Version
echo   cmd/cmd.go:2410  prints "Warning: client version is <ver>"
echo === DONE ===
