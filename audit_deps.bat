@echo off
REM Audit which MLX build dependencies are present under D:\src
setlocal EnableDelayedExpansion
set "MISSING=0"

echo ============================================================
echo  MLX build dependency audit
echo ============================================================
echo.

call :chk "ollama-source"          "D:\src\ollama\CMakeLists.txt"
call :chk "llama.cpp-b12910"       "D:\src\llama.cpp\CMakeLists.txt"
call :chk "MLX"                    "D:\src\mlx\CMakeLists.txt"
call :chk "MLX-C"                  "D:\src\mlx-c\CMakeLists.txt"
call :chk "CUTLASS-v4.4.2"         "D:\src\cutlas\include\cute\stride.hpp"
call :chk "OpenBLAS-built"         "D:\src\openblas-mlx\lib\libopenblas.lib"
call :chk "json-3.11.3"            "D:\src\json\single_include\nlohmann\json.hpp"
call :chk "cccl-v3.1.3"            "D:\src\cccl\include\cuda"
call :chk "fmt-12.1.0"             "D:\src\fmt\CMakeLists.txt"
call :chk "NVTX-v3.1.1"            "D:\src\NVTX\c\CMakeLists.txt"
call :chk "cudnn-frontend-v1.16.0" "D:\src\cudnn-frontend\CMakeLists.txt"
call :chk "dlfcn-win32-v1.4.2"     "D:\src\dlfcn-win32\CMakeLists.txt"

echo.
echo ============================================================
if "%MISSING%"=="0" (
  echo  ALL PRESENT
) else (
  echo  MISSING: %MISSING% item^(s^)
)
echo ============================================================
exit /b %MISSING%


:chk
if exist "%~2" (
  echo   OK    %~1
) else (
  echo   FAIL  %~1
  set /a MISSING+=1
)
exit /b 0
