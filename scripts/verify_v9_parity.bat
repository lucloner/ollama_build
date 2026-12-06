@echo off
REM Verify v0 and v9 submodule gitlinks are paired: same count, same SHAs,
REM all recorded as mode 160000 (gitlink) in the index.
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build"
cd /d "%ROOT%"

echo ============================================================
echo  v0 vs v9 gitlink parity
echo ============================================================
echo.
echo   %-18s %-14s %-14s %s
echo   --------------------------------------------------------------

set "MISMATCH=0"

for %%C in (ollama llama.cpp mlx mlx-c cutlas openblas fmt NVTX cudnn-frontend dlfcn-win32) do (
  set "S0="
  set "S9="
  for /f "tokens=1,2" %%A in ('git ls-files -s "v0/%%C" 2^>nul') do (
    set "M0=%%A"
    set "S0=%%B"
  )
  for /f "tokens=1,2" %%A in ('git ls-files -s "v9/%%C" 2^>nul') do (
    set "M9=%%A"
    set "S9=%%B"
  )
  set "TAG=OK"
  if not "!S0!"=="!S9!" set "TAG=SHA-DIFF"
  if not "!M0!"=="160000" set "TAG=BAD-MODE-v0"
  if not "!M9!"=="160000" set "TAG=BAD-MODE-v9"
  if not "!TAG!"=="OK" set "MISMATCH=1"
  echo   %%~C  !TAG!
  echo        v0 !M0! !S0!
  echo        v9 !M9! !S9!
)

echo.
echo ============================================================
if "!MISMATCH!"=="1" (echo  NOT PAIRED) else (echo  PAIRED - all 10 match)
echo ============================================================
echo === DONE ===
