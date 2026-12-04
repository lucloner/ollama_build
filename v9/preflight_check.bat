@echo off
REM Dry-run the precondition checks from build_ollama_v9.bat (no build, no writes)
setlocal EnableDelayedExpansion

set "SRC=D:\src\ollama"
set "SRC_OK=1"

echo === paths ===
if exist "%SRC%" (echo OK   ollama src: %SRC%) else (echo FAIL ollama src & set SRC_OK=0)
if exist "D:\src\llama.cpp" (echo OK   llama.cpp: D:\src\llama.cpp) else (echo FAIL llama.cpp & set SRC_OK=0)
if exist "D:\src\mlx" (echo OK   MLX: D:\src\mlx) else (echo FAIL MLX & set SRC_OK=0)
if exist "D:\src\mlx-c" (echo OK   MLX-C: D:\src\mlx-c) else (echo FAIL MLX-C & set SRC_OK=0)
if exist "D:\src\cutlas\include\cute\stride.hpp" (echo OK   CUTLASS) else (echo FAIL CUTLASS & set SRC_OK=0)
if exist "D:\src\openblas-mlx\lib\libopenblas.lib" (echo OK   OpenBLAS lib) else (echo FAIL OpenBLAS lib & set SRC_OK=0)
if exist "D:\src\openblas-mlx\bin\libopenblas.dll" (echo OK   OpenBLAS dll) else (echo FAIL OpenBLAS dll & set SRC_OK=0)
if exist "D:\src\openblas-mlx\include\cblas.h" (echo OK   OpenBLAS cblas.h) else (echo FAIL cblas.h & set SRC_OK=0)
if exist "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3\bin\nvcc.exe" (echo OK   CUDA 13.3 nvcc) else (echo FAIL CUDA 13.3 & set SRC_OK=0)
if exist "C:\Program Files\NVIDIA\CUDNN\v9.13\include\13.0\cudnn.h" (echo OK   cuDNN header) else (echo FAIL cuDNN & set SRC_OK=0)

echo.
echo === toolchain ===
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo FAIL vcvars64 & set SRC_OK=0) else (echo OK   vcvars64)
set "PATH=%PATH%;C:\msys64\ucrt64\bin"
where cl.exe    >nul 2>&1 && (echo OK   cl.exe) || (echo FAIL cl.exe & set SRC_OK=0)
where ninja.exe >nul 2>&1 && (echo OK   ninja)  || (echo FAIL ninja & set SRC_OK=0)
where gcc.exe   >nul 2>&1 && (echo OK   gcc)    || (echo FAIL gcc & set SRC_OK=0)

echo.
echo === target deploy dir ===
if exist "D:\Model" (echo OK   D:\Model exists) else (echo NOTE D:\Model will be created)
if exist "D:\src\ollama_build\v9\out" (echo NOTE deploy dir already exists - will be mirrored over) else (echo OK   deploy dir will be created)

echo.
if "%SRC_OK%"=="1" (echo === PREFLIGHT PASS ===) else (echo === PREFLIGHT FAIL ===)
echo === DONE ===
