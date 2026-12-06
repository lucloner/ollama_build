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
REM ???????????? broken encoding
REM Self-heal: cmd.exe reads .bat files in the console OEM code page (936 on
REM this host), not UTF-8. A single UTF-8 CJK character anywhere in this
REM file makes cmd reject it with "file format is not valid" / "??????????????????",
REM and LF-only line endings break parenthesised blocks. Editors that save
REM in UTF-8 or Unix style reintroduce both, so repair the file before doing
REM anything else. Python is already required later in this build, so using
REM it here costs nothing.
set "SELF=%~f0"
if exist "%SELF%" (
  where python >nul 2>&1
  if not errorlevel 1 (
    python "%~dp0scripts\fix_bat_encoding.py" >nul 2>&1
  )
)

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
REM Windows NCCL for the MLX distributed backend (NVIDIA/nccl PR #1922 build).
REM The MLX side needs nccl.h to compile the NCCL backend and nccl.lib to link
REM it; nccl.dll must sit next to mlx.dll at runtime.
set "NCCL_SRC=D:\src\nccl-windows-pr1922"
set "NCCL_INCLUDE_DIR=%NCCL_SRC%\build_win\include"
set "NCCL_LIB_DIR=%NCCL_SRC%\build_win\lib"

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

REM --- apply Ollama's llama.cpp compat patches -------------------------------
REM local.cmake passes -DOLLAMA_LLAMA_CPP_SKIP_COMPAT_PATCH=ON whenever a
REM local llama.cpp tree is used (it refuses to modify a developer's checkout),
REM and llama/server/CMakeLists.txt only links the compat sources in that case
REM without inserting the call sites. The result is that Ollama-specific GGUF
REM architectures are never remapped -- notably "gptoss", which llama.cpp
REM knows as "gpt-oss", so `ollama run gpt-oss:20b` dies with
REM   unknown model architecture: 'gptoss'
REM Apply the hook patch here instead, so the tree really is "already prepared"
REM as SKIP_COMPAT_PATCH assumes. git apply --check keeps it idempotent.
REM
REM Every *.patch under llama\compat is applied, in numeric filename order, the
REM same order compat.cmake uses. That covers:
REM   001-llama-cpp-hooks.patch  - gptoss/qwen35/... architecture remapping
REM   002-local-features.patch   - Windows CTRL_CLOSE_EVENT handling and the
REM                                 NVLink traffic statistics (see the v9 work
REM                                 plan doc, section 1.11.2)
REM
REM NOTE: keep this file pure ASCII. cmd.exe reads .bat files in the OEM code
REM page (936 here), so a UTF-8 CJK character in a comment makes the whole
REM script fail with "file format is not valid".
set "COMPAT_DIR=%SRC%\llama\compat"
if not exist "%COMPAT_DIR%\001-llama-cpp-hooks.patch" (
  echo ERROR: compat patch directory is missing or incomplete: %COMPAT_DIR%
  exit /b 1
)
pushd "%LLAMA_SRC%"
for %%P in ("%COMPAT_DIR%\*.patch") do (
  git apply --check "%%~fP" >nul 2>&1
  if errorlevel 1 (
    REM Either already applied, or the patch no longer fits this llama.cpp.
    git apply --reverse --check "%%~fP" >nul 2>&1
    if errorlevel 1 (
      echo ERROR: patch neither applies nor is already present: %%~nxP
      popd
      exit /b 1
    )
    echo   compat patch : %%~nxP already applied
  ) else (
    git apply "%%~fP"
    if errorlevel 1 (echo ERROR: patch failed: %%~nxP & popd & exit /b 1)
    echo   compat patch : %%~nxP applied
  )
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
if not exist "%NCCL_INCLUDE_DIR%\nccl.h"    set "MISS=1" & echo   MISSING nccl.h         %NCCL_INCLUDE_DIR%
if not exist "%NCCL_LIB_DIR%\nccl.lib"      set "MISS=1" & echo   MISSING nccl.lib       %NCCL_LIB_DIR%
if not exist "%NCCL_LIB_DIR%\nccl.dll"      set "MISS=1" & echo   MISSING nccl.dll       %NCCL_LIB_DIR%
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

REM The nested MLX tree is configured by an ExternalProject whose CONFIGURE_COMMAND
REM carries the FETCHCONTENT_SOURCE_DIR_* overrides. That step is stamp-guarded:
REM while the "ollama-mlx-cuda_v13-configure" stamp exists, ninja skips the
REM configure step entirely and only the stamp-less
REM "cmake --regenerate-during-build" rule runs, which passes no -D at all. The
REM nested cache then keeps empty FETCHCONTENT_SOURCE_DIR_* values, MLX falls
REM back to downloading OpenBLAS-0.3.33-x64.zip from GitHub release-assets, and
REM that download fails on this host with an HTTP/2 PROTOCOL_ERROR.
REM Dropping the configure stamp forces the guarded step to re-run, so the
REM overrides reach the nested cache and the local sources are used instead.
set "MLX_STAMP=%BUILDDIR%\ollama-mlx-cuda_v13-prefix\src\ollama-mlx-cuda_v13-stamp"
if exist "%MLX_STAMP%\ollama-mlx-cuda_v13-configure" (
  del /f /q "%MLX_STAMP%\ollama-mlx-cuda_v13-configure" >nul 2>&1
  echo   cleared MLX configure stamp (forces re-configure with local source overrides)
)
if exist "%MLX_STAMP%\ollama-mlx-cuda_v13-build" (
  del /f /q "%MLX_STAMP%\ollama-mlx-cuda_v13-build" >nul 2>&1
)

REM The MLX nested build decides at configure time whether the NCCL backend
REM is available. If it was configured before the NCCL arguments were added,
REM the cache has no NCCL_* entries and find_package(NCCL) stays false, so the
REM build silently compiles no_nccl.cpp and tensor parallel is unavailable at
REM runtime. Dropping just the cache (the object files stay) forces a
REM re-configure that finds NCCL, while keeping the build incremental.
if exist "%BUILDDIR%\mlx_cuda_v13\CMakeCache.txt" (
  findstr "NCCL_LIBRARIES" "%BUILDDIR%\mlx_cuda_v13\CMakeCache.txt" >nul 2>&1
  if errorlevel 1 (
    echo   clearing MLX cache (no NCCL detected yet)
    del /f /q "%BUILDDIR%\mlx_cuda_v13\CMakeCache.txt" >nul 2>&1
  )
)

REM This v9 tree was cloned from the v0 tree, so the build directory can still
REM carry v0's CMake cache. A cache whose CMAKE_HOME_DIRECTORY points at a
REM different source tree makes cmake -B/-S fail with
REM   "The source ... does not match the source ... used to generate cache"
REM and the nested ExternalProject trees (llama-server-cuda_v13, ...) would
REM keep compiling the v0 sources. Drop such a tree and reconfigure from
REM scratch. Only the cache is inspected; a clean tree is left alone so an
REM incremental build still works.
set "STALE_BUILD=0"
if exist "%BUILDDIR%\CMakeCache.txt" (
  findstr "CMAKE_HOME_DIRECTORY:INTERNAL=D:/src/ollama_build/v0/" "%BUILDDIR%\CMakeCache.txt" >nul 2>&1
  if not errorlevel 1 set "STALE_BUILD=1"
)
if exist "%BUILDDIR%\llama-server-cuda_v13\CMakeCache.txt" (
  findstr "CMAKE_HOME_DIRECTORY:INTERNAL=D:/src/ollama_build/v0/" "%BUILDDIR%\llama-server-cuda_v13\CMakeCache.txt" >nul 2>&1
  if not errorlevel 1 set "STALE_BUILD=1"
)
if "%STALE_BUILD%"=="1" (
  echo   stale v0 CMake cache detected - removing build tree
  REM rmdir /s /q cannot delete files whose name is a reserved Windows
  REM device name ("nul" and friends); robocopy mirroring an empty directory
  REM over the tree removes them as well.
  set "EMPTYDIR=%TEMP%\bja_empty_build"
  if not exist "%EMPTYDIR%" mkdir "%EMPTYDIR%" >nul 2>&1
  robocopy "%EMPTYDIR%" "%BUILDDIR%" /MIR /NFL /NDL /NJH /NJS /NC /NS >nul 2>&1
  rmdir /s /q "%BUILDDIR%" >nul 2>&1
  if exist "%BUILDDIR%" (
    echo   robocopy cleanup, second pass
    robocopy "%EMPTYDIR%" "%BUILDDIR%" /MIR /NFL /NDL /NJH /NJS /NC /NS >nul 2>&1
    rmdir /s /q "%BUILDDIR%" >nul 2>&1
  )
  if exist "%BUILDDIR%" (
    echo ERROR: could not remove stale build tree %BUILDDIR%
    echo        close any process holding it and retry.
    exit /b 1
  )
  echo   removed %BUILDDIR%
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
  "-DNCCL_INCLUDE_DIR=%NCCL_INCLUDE_DIR:\=/%" ^
  "-DNCCL_LIB_DIR=%NCCL_LIB_DIR:\=/%" ^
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

REM nccl.dll must sit next to mlx.dll: the MLX NCCL backend loads it at
REM runtime through the Windows loader, not through an explicit path.
if exist "%DEPLOY%\lib\ollama\mlx_cuda_v13" (
  copy /y "%NCCL_LIB_DIR%\nccl.dll" "%DEPLOY%\lib\ollama\mlx_cuda_v13\nccl.dll" >nul
  if exist "%DEPLOY%\lib\ollama\mlx_cuda_v13\nccl.dll" (
    echo   deployed nccl.dll
  ) else (
    echo   WARNING: could not deploy nccl.dll - MLX tensor parallel will not start
  )
)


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

echo.
echo -- nccl (MLX tensor parallel) --
if exist "%DEPLOY%\lib\ollama\mlx_cuda_v13\nccl.dll" (
  echo   OK  mlx_cuda_v13\nccl.dll
) else (
  echo   MISSING mlx_cuda_v13\nccl.dll  ^(MLX tensor parallel unavailable^)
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
