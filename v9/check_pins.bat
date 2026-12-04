@echo off
REM Verify every component matches what ollama 0.40.21 pins.
REM Reads the pin from ollama's own version files, then checks the local tree.
setlocal EnableDelayedExpansion

echo ============================================================
echo  ollama 0.40.21 - submodule pin check
echo ============================================================
echo.

REM ---- read pins from ollama ----
set "PIN_LLAMA="
set "PIN_MLX="
set "PIN_MLXC="
for /f "usebackq delims=" %%V in ("D:\src\ollama\LLAMA_CPP_VERSION") do set "PIN_LLAMA=%%V"
for /f "usebackq delims=" %%V in ("D:\src\ollama\MLX_VERSION") do set "PIN_MLX=%%V"
for /f "usebackq delims=" %%V in ("D:\src\ollama\MLX_C_VERSION") do set "PIN_MLXC=%%V"

echo   pinned llama.cpp : !PIN_LLAMA!
echo   pinned MLX       : !PIN_MLX!
echo   pinned MLX-C     : !PIN_MLXC!
echo.

echo ============================================================
echo  llama.cpp
echo ============================================================
pushd D:\src\llama.cpp
set "CUR="
for /f "delims=" %%H in ('git rev-parse HEAD 2^>nul') do set "CUR=%%H"
set "DESC="
for /f "delims=" %%D in ('git describe --tags --always 2^>nul') do set "DESC=%%D"
set "ONPIN="
for /f "delims=" %%T in ('git rev-parse "!PIN_LLAMA!^{commit}" 2^>nul') do set "ONPIN=%%T"
echo   current HEAD : !CUR!
echo   describe     : !DESC!
if /I "!CUR!"=="!ONPIN!" (
  echo   MATCH pin !PIN_LLAMA!
) else (
  echo   MISMATCH - pin !PIN_LLAMA! resolves to !ONPIN!
)
popd
echo.

echo ============================================================
echo  MLX
echo ============================================================
pushd D:\src\mlx
set "CUR="
for /f "delims=" %%H in ('git rev-parse HEAD 2^>nul') do set "CUR=%%H"
if /I "!CUR!"=="!PIN_MLX!" (echo   MATCH  !CUR!) else (echo   MISMATCH current=!CUR! pin=!PIN_MLX!)
popd
echo.

echo ============================================================
echo  MLX-C
echo ============================================================
pushd D:\src\mlx-c
set "CUR="
for /f "delims=" %%H in ('git rev-parse HEAD 2^>nul') do set "CUR=%%H"
if /I "!CUR!"=="!PIN_MLXC!" (echo   MATCH  !CUR!) else (echo   MISMATCH current=!CUR! pin=!PIN_MLXC!)
set "N=0"
for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a N+=1
echo   local changes: !N!
popd
echo.

echo === DONE ===
