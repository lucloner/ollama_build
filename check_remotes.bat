@echo off
REM Verify every remote ref a fresh clone would need actually exists.
REM Uses gh-proxy because direct GitHub access times out on this host.
setlocal EnableDelayedExpansion

set "MIR=https://gh-proxy.com/https://github.com"

echo ============================================================
echo  remote reachability check
echo ============================================================
echo.

call :ref "ollama_build" "%MIR%/lucloner/ollama_build.git" "refs/heads/master"
call :ref "ollama"       "%MIR%/lucloner/ollama.git"       "refs/heads/lucloner/v0.40.21/v0"
call :ref "llama.cpp"    "%MIR%/lucloner/llama.cpp.git"    "refs/heads/lucloner/v0.40.21/v0"
call :ref "mlx-c"        "%MIR%/lucloner/mlx-c.git"        "refs/heads/lucloner/v0.40.21/v0"
call :ref "cutlass"      "%MIR%/lucloner/cutlass.git"      "refs/heads/lucloner/v0.40.21/v0"

echo.
call :url "mlx"           "%MIR%/ml-explore/mlx.git"
call :url "openblas"      "%MIR%/OpenMathLib/OpenBLAS.git"
call :url "NVTX"          "%MIR%/NVIDIA/NVTX.git"
call :url "cudnn-frontend" "%MIR%/NVIDIA/cudnn-frontend.git"
call :url "fmt"           "%MIR%/fmtlib/fmt.git"
call :url "dlfcn-win32"   "%MIR%/dlfcn-win32/dlfcn-win32.git"

echo === DONE ===
exit /b 0


:ref
echo   %~1
git ls-remote "%~2" "%~3" 2>nul > "%TEMP%\refcheck.txt"
set "LINE="
for /f "delims=" %%L in ('type "%TEMP%\refcheck.txt"') do set "LINE=%%L"
if defined LINE (
  echo     OK   %~3
) else (
  echo     FAIL %~3 not found
)
exit /b 0


:url
echo   %~1
git ls-remote "%~2" > "%TEMP%\urlcheck.txt" 2>nul
set "N=0"
for /f "delims=" %%L in ('type "%TEMP%\urlcheck.txt"') do set /a N+=1
if "!N!"=="0" (
  echo     FAIL repository not reachable
) else (
  echo     OK   !N! refs
)
exit /b 0
