@echo off
REM ============================================================================
REM  Ollama v9 build - CUDA 13.3 + MLX(CUDA) + CUTLASS sm75 fix
REM
REM  SELF-CONTAINED: every source, dependency and build artefact lives under
REM  D:\src\ollama_build\v9. Nothing outside this tree is used except the
REM  installed toolchains (VS2022, CUDA 13.3, cuDNN, Go, CMake, Ninja, gcc).
REM
REM  Usage (PowerShell or cmd, NO admin needed):
REM      D:\src\ollama_build\v9\build_ollama_v9.bat
REM
REM  Takes 30-60 min. Do not close the window.
REM
REM  Why each setting exists (learned by actually running the build):
REM    * CUDA v13.3, not v13.0 - v13.0 ships 58 corrupt CCCL headers which
REM      produce "fatal error C1004" inside every .cu file.
REM    * CL=/utf-8 - MSVC here defaults to code page 936; MLX/xgrammar sources
REM      contain UTF-8 literals (U+2581) that GBK misparses as C2001.
REM    * gcc appended LAST - Go cgo needs gcc, but MSYS2 first on PATH would
REM      hijack cmake/ld/windres away from MSVC and break CUDA linking.
REM    * GOPROXY=goproxy.cn - proxy.golang.org is unreachable from this host.
REM    * MLX_USE_CCACHE=OFF - with it ON, ccache reports success without
REM      writing version.cpp.obj, so the link fails with LNK1181.
REM    * OpenBLAS via junction - MLX declares it as a URL download and
REM      local.cmake does not forward its source-dir override.
REM ============================================================================
setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v9"
set "SRC=%ROOT%\ollama"
set "BUILDDIR=%SRC%\build"
set "LOGDIR=%ROOT%\logs"
set "DEPLOY=%ROOT%\out"

set "LLAMA_SRC=%ROOT%\llama.cpp"
set "MLX_SRC=%ROOT%\mlx"
set "MLXC_SRC=%ROOT%\mlx-c"
set "CUTLASS_SRC=%ROOT%\cutlas"
set "OPENBLAS_MLX=%ROOT%\openblas-mlx"
set "JSON_SRC=%ROOT%\json"
set "CCCL_SRC=%ROOT%\cccl"
set "FMT_SRC=%ROOT%\fmt"
set "NVTX_SRC=%ROOT%\NVTX"
set "CUDNNFE_SRC=%ROOT%\cudnn-frontend"
set "DLFCN_SRC=%ROOT%\dlfcn-win32"

if not exist "%LOGDIR%" mkdir "%LOGDIR%"

echo.
echo ============================================================
echo  [1/7] Preparing  (vendored sources only)
echo ============================================================

REM --- toolchain -------------------------------------------------------------
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo ERROR: vcvars64.bat failed - is VS2022 installed? & exit /b 1)

set "VSLANG=1033"
set "CL=/utf-8"

set "CUDA_PATH=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3"
set "CUDA_PATH_V13_3=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3"
set "CUDACXX=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.3\bin\nvcc.exe"
set "PATH=%CUDA_PATH%\bin;%PATH%"
set "CUDNN_INCLUDE_PATH=C:\Program Files\NVIDIA\CUDNN\v9.13\include\13.0"
set "CUDNN_LIBRARY_PATH=C:\Program Files\NVIDIA\CUDNN\v9.13\lib\13.0\x64"
set "CUDNN_ROOT_DIR=C:\Program Files\NVIDIA\CUDNN\v9.13"

REM gcc LAST on PATH: available to cgo, never shadows MSVC tools
set "PATH=%PATH%;C:\msys64\ucrt64\bin"

set "GOPROXY=https://goproxy.cn,direct"
set "CMAKE_GENERATOR=Ninja"

set "OLLAMA_LLAMA_CPP_SOURCE=%LLAMA_SRC%"
set "OLLAMA_MLX_SOURCE=%MLX_SRC%"
set "OLLAMA_MLX_C_SOURCE=%MLXC_SRC%"

REM --- apply Ollama's llama.cpp compat patch --------------------------------
REM local.cmake passes -DOLLAMA_LLAMA_CPP_SKIP_COMPAT_PATCH=ON whenever a
REM local llama.cpp tree is used (it refuses to modify a developer's checkout),
REM and llama/server/CMakeLists.txt only links the compat sources in that case
REM without inserting the call sites. The result is that Ollama-specific GGUF
REM architectures are never remapped -- notably "gptoss", which llama.cpp
REM knows as "gpt-oss", so `ollama run gpt-oss:20b` dies with
REM   unknown model architecture: 'gptoss'
REM Apply the hook patch here instead, so the tree really is "already prepared"
REM as SKIP_COMPAT_PATCH assumes. git apply --check keeps it idempotent.
set "COMPAT_PATCH=%SRC%\llama\compat\001-llama-cpp-hooks.patch"
if not exist "%COMPAT_PATCH%" (
  echo ERROR: compat patch not found at %COMPAT_PATCH%
  exit /b 1
)
pushd "%LLAMA_SRC%"
git apply --check "%COMPAT_PATCH%" >nul 2>&1
if errorlevel 1 (
  REM Either already applied, or the patch no longer fits this llama.cpp.
  findstr /C:"llama-ollama-compat.h" src\llama-model-loader.cpp >nul 2>&1
  if errorlevel 1 (
    echo ERROR: compat patch neither applies nor is already present
    popd
    exit /b 1
  )
  echo   compat patch : already applied
) else (
  git apply "%COMPAT_PATCH%"
  if errorlevel 1 (echo ERROR: compat patch failed & popd & exit /b 1)
  echo   compat patch : applied ^(enables gptoss/qwen35/... arch remapping^)
)
popd

echo   root     : %ROOT%
echo   source   : %SRC%
echo   deploy   : %DEPLOY%
echo   CUDA     : %CUDA_PATH%
echo   llama.cpp: %LLAMA_SRC%
echo   MLX      : %MLX_SRC%
echo   MLX-C    : %MLXC_SRC%
echo   CUTLASS  : %CUTLASS_SRC%
echo   OpenBLAS : %OPENBLAS_MLX%

REM --- sanity checks ---------------------------------------------------------
set "MISS="
if not exist "%SRC%\CMakeLists.txt"          set "MISS=1" & echo   MISSING ollama        %SRC%
if not exist "%LLAMA_SRC%\CMakeLists.txt"    set "MISS=1" & echo   MISSING llama.cpp     %LLAMA_SRC%
if not exist "%MLX_SRC%\CMakeLists.txt"      set "MISS=1" & echo   MISSING MLX           %MLX_SRC%
if not exist "%MLXC_SRC%\CMakeLists.txt"     set "MISS=1" & echo   MISSING MLX-C         %MLXC_SRC%
if not exist "%CUTLASS_SRC%\include\cute\stride.hpp" set "MISS=1" & echo   MISSING CUTLASS %CUTLASS_SRC%
if not exist "%JSON_SRC%\single_include\nlohmann\json.hpp" set "MISS=1" & echo   MISSING json %JSON_SRC%
if not exist "%CCCL_SRC%\include\cuda"       set "MISS=1" & echo   MISSING cccl          %CCCL_SRC%
if not exist "%FMT_SRC%\CMakeLists.txt"      set "MISS=1" & echo   MISSING fmt           %FMT_SRC%
if not exist "%NVTX_SRC%\c\CMakeLists.txt"   set "MISS=1" & echo   MISSING NVTX          %NVTX_SRC%
if not exist "%CUDNNFE_SRC%\CMakeLists.txt"  set "MISS=1" & echo   MISSING cudnn-frontend %CUDNNFE_SRC%
if not exist "%DLFCN_SRC%\CMakeLists.txt"    set "MISS=1" & echo   MISSING dlfcn-win32   %DLFCN_SRC%
if defined MISS (echo ERROR: vendored sources incomplete & exit /b 1)

if not exist "%CUDA_PATH%\bin\nvcc.exe" (echo ERROR: CUDA v13.3 nvcc not found & exit /b 1)
where cl.exe    >nul 2>&1 || (echo ERROR: cl.exe not on PATH & exit /b 1)
where ninja.exe >nul 2>&1 || (echo ERROR: ninja.exe not on PATH & exit /b 1)
where gcc.exe   >nul 2>&1 || (echo ERROR: gcc.exe not on PATH ^(cgo needs it^) & exit /b 1)


echo.
echo ============================================================
echo  [2/7] OpenBLAS + dependency wiring
echo ============================================================
REM Build OpenBLAS from the vendored source if its MLX-layout output is absent.
call "%ROOT%\build_openblas_local.bat"
if errorlevel 1 (echo ERROR: OpenBLAS step failed & exit /b 1)

set "OBLINK=%BUILDDIR%\mlx_cuda_v13\_deps\openblas-src"
if not exist "%BUILDDIR%\mlx_cuda_v13\_deps" mkdir "%BUILDDIR%\mlx_cuda_v13\_deps" >nul 2>&1
if exist "%OBLINK%" (
  rmdir "%OBLINK%" 2>nul
  if exist "%OBLINK%" rmdir /s /q "%OBLINK%"
)
mklink /J "%OBLINK%" "%OPENBLAS_MLX%" >nul
if errorlevel 1 (
  echo ERROR: could not create junction %OBLINK% -^> %OPENBLAS_MLX%
  echo        If a previous run left a locked dir, delete it manually and retry.
  exit /b 1
)
echo   openblas junction : %OBLINK% -^> %OPENBLAS_MLX%

REM Stale populate caches make FetchContent retry the network even when a source
REM override is set. Drop them so the overrides take effect cleanly.
for %%D in (openblas json cccl fmt nvtx3 cudnn dlfcn-win32) do (
  if exist "%BUILDDIR%\mlx_cuda_v13\_deps\%%D-subbuild" (
    rmdir /s /q "%BUILDDIR%\mlx_cuda_v13\_deps\%%D-subbuild" 2>nul
    echo   cleared stale %%D-subbuild
  )
)


echo.
echo ============================================================
echo  [3/7] CMake configure
echo ============================================================
REM TITAN RTX = sm_75. Passed explicitly because "native" detection fails under
REM this MSYS2-gcc-on-PATH setup.
REM
REM local.cmake (patched in this tree) forwards these to the nested MLX
REM configure. CMAKE_TOOLCHAIN_FILE is NOT propagated by ExternalProject, so the
REM overrides have to be set on THIS outer configure.
REM
REM Version: derived the way ollama's own build_windows.ps1 does it; local.cmake
REM strips a leading "v" and embeds the rest via -X=.../version.Version=<value>.
REM `for /f ... in ('git -C "path" ...')` mis-parses quoted paths, so capture to
REM a temp file first.
set "OLLAMA_VERSION="
if not defined OLLAMA_VERSION (
  set "VERFILE=%LOGDIR%\version.txt"
  git -C "%SRC%" describe --tags --first-parent --abbrev=7 --long --dirty --always > "!VERFILE!" 2>nul
  if exist "!VERFILE!" (
    for /f "usebackq delims=" %%V in ("!VERFILE!") do set "OLLAMA_VERSION=%%V"
  )
)
if not defined OLLAMA_VERSION set "OLLAMA_VERSION=0.0.0-v0"
echo   version  : %OLLAMA_VERSION%

cmake -B "%BUILDDIR%" -S "%SRC%" -G Ninja ^
  -DOLLAMA_LLAMA_BACKENDS=cuda_v13 ^
  -DOLLAMA_MLX_BACKENDS=cuda_v13 ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DCMAKE_CUDA_ARCHITECTURES=75 ^
  -DMLX_CUDA_ARCHITECTURES=75 ^
  -DGGML_CCACHE=OFF ^
  -DMLX_USE_CCACHE=OFF ^
  "-DOLLAMA_VERSION=%OLLAMA_VERSION%" ^
  "-DFETCHCONTENT_SOURCE_DIR_OPENBLAS=%OPENBLAS_MLX:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_JSON=%JSON_SRC:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_CUTLASS=%CUTLASS_SRC:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_CCCL=%CCCL_SRC:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_FMT=%FMT_SRC:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_NVTX3=%NVTX_SRC:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_CUDNN=%CUDNNFE_SRC:\=/%" ^
  "-DFETCHCONTENT_SOURCE_DIR_DLFCN-WIN32=%DLFCN_SRC:\=/%" ^
  > "%LOGDIR%\configure.log" 2>&1

if errorlevel 1 (
  echo ERROR: configure failed - see "%LOGDIR%\configure.log"
  findstr /C:"CMake Error" /C:"error" "%LOGDIR%\configure.log"
  exit /b 1
)
echo   configure OK

findstr /C:"Using local MLX source" "%LOGDIR%\configure.log" >nul 2>&1
if errorlevel 1 echo   WARNING: MLX local source line not found in configure log
findstr /C:"Using local llama.cpp source" "%LOGDIR%\configure.log" >nul 2>&1
if errorlevel 1 echo   WARNING: llama.cpp local source line not found in configure log


echo.
echo ============================================================
echo  [4/7] Build  (30-60 min - progress goes to the log)
echo ============================================================
echo   log: "%LOGDIR%\build.log"
echo.
cmake --build "%BUILDDIR%" --parallel > "%LOGDIR%\build.log" 2>&1
set "RC=!errorlevel!"

if not "!RC!"=="0" (
  echo.
  echo ERROR: build failed with rc=!RC!
  echo ---- first failures ----
  findstr /N /C:"FAILED:" /C:"error C" /C:"fatal error" "%LOGDIR%\build.log"
  exit /b !RC!
)


echo.
echo ============================================================
echo  [5/7] Collecting payload
echo ============================================================
if not exist "%BUILDDIR%\lib\ollama" (
  echo ERROR: payload dir %BUILDDIR%\lib\ollama not found
  exit /b 1
)


echo.
echo ============================================================
echo  [6/7] Deploying to %DEPLOY%
echo ============================================================
REM v9\out is a clean staging dir owned by this build, so it is simply
REM recreated each run rather than backed up like the old external target.
if exist "%DEPLOY%" rmdir /s /q "%DEPLOY%"
mkdir "%DEPLOY%\lib\ollama" 2>nul
if not exist "%DEPLOY%\lib\ollama" (
  echo ERROR: cannot create %DEPLOY%\lib\ollama
  exit /b 1
)

REM robocopy: /MIR mirrors. Exit codes 0-7 are success.
robocopy "%BUILDDIR%\lib\ollama" "%DEPLOY%\lib\ollama" /MIR /NFL /NDL /NJH /NJS /nc /ns /np >nul
if errorlevel 8 (
  echo ERROR: robocopy failed copying lib payload
  exit /b 1
)

if exist "%SRC%\ollama.exe" (
  copy /y "%SRC%\ollama.exe" "%DEPLOY%\ollama.exe" >nul
  if errorlevel 1 (echo ERROR: copy ollama.exe failed & exit /b 1)
) else (
  echo ERROR: %SRC%\ollama.exe not found after build
  exit /b 1
)
echo   deployed


echo.
echo ============================================================
echo  [7/7] Verifying
echo ============================================================
echo.
echo -- version --
"%DEPLOY%\ollama.exe" --version

echo.
echo -- cuda backend --
if exist "%DEPLOY%\lib\ollama\cuda_v13\ggml-cuda.dll" (
  echo   OK  cuda_v13\ggml-cuda.dll
) else (
  echo   MISSING cuda_v13\ggml-cuda.dll
)

echo.
echo -- mlx backend --
if exist "%DEPLOY%\lib\ollama\mlx_cuda_v13\mlxc.dll" (
  echo   OK  mlx_cuda_v13\mlxc.dll
) else (
  echo   MISSING mlx_cuda_v13\mlxc.dll  ^(MLX likely failed to build^)
)
dir /b "%DEPLOY%\lib\ollama\mlx_cuda_v13" 2>nul

echo.
echo ============================================================
echo  DONE
echo ============================================================
echo   deploy : %DEPLOY%
echo   logs   : %LOGDIR%
echo.
endlocal
exit /b 0
