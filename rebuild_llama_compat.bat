@echo off
REM ============================================================================
REM  Rebuild llama CUDA backend with Ollama's compat layer, then redeploy.
REM
REM  WHY: local.cmake passes -DOLLAMA_LLAMA_CPP_SKIP_COMPAT_PATCH=ON whenever a
REM  local llama.cpp tree is used, and llama/server/CMakeLists.txt only *links*
REM  the compat sources in that case without inserting the call sites. Ollama
REM  specific GGUF architectures are therefore never remapped - notably
REM  "gptoss", which llama.cpp knows as "gpt-oss":
REM      error loading model: unknown model architecture: 'gptoss'
REM
REM  build_ollama_v9.bat now applies llama/compat/001-llama-cpp-hooks.patch to
REM  the vendored llama.cpp, so the tree really is "already prepared".
REM  This script rebuilds just the affected backend and redeploys it.
REM
REM  Safe to re-run. Takes 10-40 min from cold, seconds when nothing changed.
REM ============================================================================
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v9"
set "SRC=%ROOT%\ollama"
set "LLAMA_SRC=%ROOT%\llama.cpp"
set "BUILDDIR=%SRC%\build"
set "LOGDIR=%ROOT%\logs"
set "DEPLOY=%ROOT%\out"
set "COMPAT_PATCH=%SRC%\llama\compat\001-llama-cpp-hooks.patch"

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

echo.
echo ============================================================
echo  [1/5] Prepare toolchain
echo ============================================================
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo ERROR: vcvars64.bat failed & exit /b 1)

set "VSLANG=1033"
set "CL=/utf-8"

set "CUDA_PATH=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3"
set "CUDA_PATH_V13_3=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3"
set "CUDACXX=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3\bin\nvcc.exe"
set "PATH=%CUDA_PATH%\bin;%PATH%"
set "CUDNN_INCLUDE_PATH=C:\Program Files\NVIDIA\CUDNN\v9.13\include\13.0"
set "CUDNN_LIBRARY_PATH=C:\Program Files\NVIDIA\CUDNN\v9.13\lib\13.0\x64"
set "CUDNN_ROOT_DIR=C:\Program Files\NVIDIA\CUDNN\v9.13"

REM gcc LAST: cgo needs it, but MSYS2 must not shadow MSVC cmake/ld/windres
set "PATH=%PATH%;C:\msys64\ucrt64\bin"

set "GOPROXY=https://goproxy.cn,direct"
set "CMAKE_GENERATOR=Ninja"

set "OLLAMA_LLAMA_CPP_SOURCE=%LLAMA_SRC%"
set "OLLAMA_MLX_SOURCE=%ROOT%\mlx"
set "OLLAMA_MLX_C_SOURCE=%ROOT%\mlx-c"

if not exist "%COMPAT_PATCH%" (
  echo ERROR: compat patch missing: %COMPAT_PATCH%
  exit /b 1
)


echo.
echo ============================================================
echo  [2/5] Ensure compat patch is applied to llama.cpp
echo ============================================================
pushd "%LLAMA_SRC%"
git apply --check "%COMPAT_PATCH%" >nul 2>&1
if errorlevel 1 (
  findstr /C:"llama-ollama-compat.h" src\llama-model-loader.cpp >nul 2>&1
  if errorlevel 1 (
    echo   ERROR: patch neither applies nor is present
    popd
    exit /b 1
  )
  echo   already applied
) else (
  git apply "%COMPAT_PATCH%"
  if errorlevel 1 (echo   ERROR: patch failed & popd & exit /b 1)
  echo   applied
)
popd


echo.
echo ============================================================
echo  [3/5] Force a clean configure of the cuda_v13 backend
echo ============================================================
REM The compat sources are added via file(GLOB CONFIGURE_DEPENDS). A tree that
REM was configured *before* the patch existed will never pick them up, and
REM ninja then reports "no work to do". Remove both the nested build tree and
REM the ExternalProject stamps so the next build really reconfigures.
if exist "%BUILDDIR%\llama-server-cuda_v13" (
  rmdir /s /q "%BUILDDIR%\llama-server-cuda_v13"
  echo   removed llama-server-cuda_v13
)
if exist "%BUILDDIR%\ollama-llama-server-cuda_v13-prefix" (
  rmdir /s /q "%BUILDDIR%\ollama-llama-server-cuda_v13-prefix"
  echo   removed ExternalProject stamps
)


echo.
echo ============================================================
echo  [4/5] Build  (10-40 min - log: %LOGDIR%\rebuild_llama.log)
echo ============================================================
cmake --build "%BUILDDIR%" --target ollama-llama-server-cuda_v13 > "%LOGDIR%\rebuild_llama.log" 2>&1
if errorlevel 1 (
  echo.
  echo ERROR: build failed
  echo ---- first failures ----
  findstr /N /C:"FAILED:" /C:"error C" /C:"fatal error" "%LOGDIR%\rebuild_llama.log"
  exit /b 1
)
echo   build OK


echo.
echo ============================================================
echo  [5/5] Verify + deploy
echo ============================================================
set "COMPAT_OBJ="
for /f "delims=" %%F in ('dir /b /s "%BUILDDIR%\llama-server-cuda_v13\*ollama-compat*.obj" 2^>nul') do if not defined COMPAT_OBJ set "COMPAT_OBJ=%%F"
if defined COMPAT_OBJ (
  echo   OK  compat object compiled
) else (
  echo   WARN compat object not found in build tree
)

REM llama-server-impl.dll lives in lib\ollama, not the cuda_v13 subdir
set "DLL=%BUILDDIR%\lib\ollama\llama-server-impl.dll"
if not exist "%DLL%" (
  echo   ERROR: %DLL% not built
  exit /b 1
)
findstr /C:"gptoss" "%DLL%" >nul 2>&1
if errorlevel 1 (
  echo   WARN 'gptoss' string not found in fresh llama-server-impl.dll
) else (
  echo   OK  'gptoss' architecture mapping present
)

echo.
echo   deploying to %DEPLOY%\lib\ollama
robocopy "%BUILDDIR%\lib\ollama" "%DEPLOY%\lib\ollama" /E /NFL /NDL /NJH /NJS /nc /ns /np >nul
if errorlevel 8 (echo ERROR: robocopy failed & exit /b 1)

copy /y "%SRC%\ollama.exe" "%DEPLOY%\ollama.exe" >nul 2>&1

echo.
findstr /C:"gptoss" "%DEPLOY%\lib\ollama\llama-server-impl.dll" >nul 2>&1
if errorlevel 1 (
  echo   DEPLOYED: 'gptoss' still absent - compat did NOT make it into the payload
  echo   check %LOGDIR%\rebuild_llama.log
) else (
  echo   DEPLOYED: 'gptoss' present - gpt-oss / gptoss models should now load
)

echo.
echo ============================================================
echo  DONE
echo ============================================================
echo   log    : %LOGDIR%\rebuild_llama.log
echo   deploy : %DEPLOY%
echo.
endlocal
exit /b 0
