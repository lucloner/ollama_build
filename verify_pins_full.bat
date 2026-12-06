@echo off
REM Full pin verification for an ollama 0.40.21 build.
REM Compares each local component against what ollama/MLX actually require.
setlocal EnableDelayedExpansion

echo ============================================================
echo  ollama 0.40.21 build - component pin report
echo ============================================================
echo.

call :pin "LLAMA_CPP_VERSION"
call :pin "MLX_VERSION"
call :pin "MLX_C_VERSION"
echo.

call :expect "llama.cpp" "D:\src\llama.cpp" "%PIN_LLAMA_CPP_VERSION%" tag
call :expect "MLX"       "D:\src\mlx"       "%PIN_MLX_VERSION%"       sha
call :expect "MLX-C"     "D:\src\mlx-c"     "%PIN_MLX_C_VERSION%"     sha

REM CUTLASS: MLX pins v4.4.2; we carry a local patch on branch lucloner/TU102
echo ============================================================
echo  CUTLASS  (expected v4.4.2 + local sm75 patch)
echo ============================================================
pushd D:\src\cutlas
set "BR="
for /f "delims=" %%B in ('git rev-parse --abbrev-ref HEAD 2^>nul') do set "BR=%%B"
set "DSC="
for /f "delims=" %%D in ('git describe --tags --always 2^>nul') do set "DSC=%%D"
set "N=0"
for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a N+=1
echo   branch  : !BR!
echo   describe: !DSC!
echo   changes : !N!
echo   patch   : !N! == 0 means the sm75 fix is committed
popd
echo.

echo ============================================================
echo  other FetchContent deps (version must match MLX source)
echo ============================================================
call :ver "cccl"           "D:\src\cccl"
call :ver "fmt"            "D:\src\fmt"            12.1.0
call :ver "NVTX"           "D:\src\NVTX"           v3.1.1
call :ver "cudnn-frontend" "D:\src\cudnn-frontend" v1.16.0
call :ver "dlfcn-win32"    "D:\src\dlfcn-win32"    v1.4.2
call :ver "OpenBLAS"       "D:\src\openblas"       v0.3.33
echo.
call :file "json" "D:\src\json\single_include\nlohmann\json.hpp"
call :file "OpenBLAS built" "D:\src\openblas-mlx\lib\libopenblas.lib"

echo.
echo === DONE ===
exit /b 0


:pin
for /f "usebackq delims=" %%V in ("D:\src\ollama\%~1") do set "PIN_%~1=%%V"
echo   %~1 = !PIN_%~1!
exit /b 0


:expect
REM %1 name  %2 path  %3 expected  %4 tag^|sha
if not exist "%~2\.git" (echo   %~1: MISSING & exit /b 0)
pushd "%~2"
set "OK=0"
if /I "%~4"=="tag" (
  for /f "delims=" %%C in ('git rev-parse "%~3^{commit}" 2^>nul') do set "WANT=%%C"
) else (
  set "WANT=%~3"
)
set "CUR="
for /f "delims=" %%H in ('git rev-parse HEAD 2^>nul') do set "CUR=%%H"
if /I "!CUR!"=="!WANT!" (set "OK=1")
echo ============================================================
echo  %~1
echo ============================================================
echo   want : %~3
echo   have : !CUR!
if "!OK!"=="1" (echo   RESULT: MATCH) else (echo   RESULT: *** MISMATCH ***)
set "N=0"
for /f "delims=" %%L in ('git status --porcelain 2^>nul') do set /a N+=1
echo   local changes: !N!
popd
echo.
exit /b 0


:ver
REM %1 name  %2 path  [%3 expected tag]
if not exist "%~2\.git" (echo   %~1: not a git repo & exit /b 0)
pushd "%~2"
set "DSC="
for /f "delims=" %%D in ('git describe --tags --always 2^>nul') do set "DSC=%%D"
if "%~3"=="" (
  echo   %~1: !DSC!
) else (
  if /I "!DSC!"=="%~3" (echo   %~1: !DSC!  OK) else (echo   %~1: !DSC!  expected %~3  *** MISMATCH ***^)
)
popd
exit /b 0


:file
if exist "%~2" (echo   %~1: present) else (echo   %~1: MISSING)
exit /b 0
