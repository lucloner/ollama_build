@echo off
REM Build OpenBLAS 0.3.33 from the vendored source at v9\openblas, producing the
REM layout MLX expects, entirely inside D:\src\ollama_build\v9.
REM
REM MLX declares OpenBLAS as a URL download of a prebuilt zip whose layout is:
REM   <root>/include/cblas.h          (MLX does #include <cblas.h>)
REM   <root>/lib/libopenblas.lib
REM   <root>/bin/libopenblas.dll
REM The source build installs as include/openblas/*.h, lib/openblas.lib and
REM bin/openblas.dll, so this script reshapes it into openblas-mlx.
REM ???????????? broken encoding
REM Self-heal the encoding before anything else: cmd.exe reads .bat files in
REM the console OEM code page (936 here), so a UTF-8 CJK character or LF-only
REM line endings make cmd reject the whole file.
where python >nul 2>&1
if not errorlevel 1 (
  python "%~dp0scripts\fix_bat_encoding.py" >nul 2>&1
)

setlocal EnableDelayedExpansion

set "ROOT=D:\src\ollama_build\v9"
set "SRC=%ROOT%\openblas"
set "BLD=%ROOT%\openblas-build"
set "OUT=%ROOT%\openblas-out"
set "DST=%ROOT%\openblas-mlx"

if not exist "%SRC%\CMakeLists.txt" (
  echo ERROR: OpenBLAS source not found at %SRC%
  exit /b 1
)

REM This v9 tree was cloned from the v0 tree, so the OpenBLAS build directory
REM can still carry v0's CMake cache. CMake then refuses to reconfigure with
REM   "The source ... does not match the source ... used to generate cache".
REM Drop such a tree and configure from scratch. This runs before the
REM "already built" short-circuit, because the stale cache has to go even
REM when the install output is reused and no OpenBLAS build is performed.
if exist "%BLD%\CMakeCache.txt" (
  findstr "CMAKE_HOME_DIRECTORY:INTERNAL=D:/src/ollama_build/v0/" "%BLD%\CMakeCache.txt" >nul 2>&1
  if not errorlevel 1 (
    echo   stale v0 CMake cache detected - removing %BLD%
    set "EMPTYDIR=%TEMP%\bja_empty_build"
    if not exist "%EMPTYDIR%" mkdir "%EMPTYDIR%" >nul 2>&1
    robocopy "%EMPTYDIR%" "%BLD%" /MIR /NFL /NDL /NJH /NJS /NC /NS >nul 2>&1
    rmdir /s /q "%BLD%" >nul 2>&1
    if not exist "%BLD%" mkdir "%BLD%"
  )
)

REM Already built? Check the final layout, not the intermediates.
if exist "%DST%\lib\libopenblas.lib" if exist "%DST%\include\cblas.h" (
  echo   OpenBLAS already built at %DST% - skipping
  goto :verify
)

call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 (echo ERROR: vcvars64 failed & exit /b 1)
set "CL=/utf-8"

if not exist "%BLD%" mkdir "%BLD%"
if not exist "%OUT%" mkdir "%OUT%"

echo === configure OpenBLAS ===
cmake -B "%BLD%" -S "%SRC%" -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DBUILD_SHARED_LIBS=ON ^
  -DBUILD_STATIC_LIBS=OFF ^
  -DBUILD_TESTING=OFF ^
  -DNOFORTRAN=ON ^
  -DCMAKE_INSTALL_PREFIX="%OUT%" ^
  > "%BLD%\configure.log" 2>&1
if errorlevel 1 (
  echo ERROR: OpenBLAS configure failed - see %BLD%\configure.log
  findstr /C:"CMake Error" "%BLD%\configure.log"
  exit /b 1
)
echo   configure OK

echo === build OpenBLAS (this takes a few minutes) ===
cmake --build "%BLD%" --parallel > "%BLD%\build.log" 2>&1
if errorlevel 1 (
  echo ERROR: OpenBLAS build failed - see %BLD%\build.log
  findstr /C:"error" "%BLD%\build.log"
  exit /b 1
)
echo   build OK

echo === install OpenBLAS ===
cmake --install "%BLD%" > "%BLD%\install.log" 2>&1
if errorlevel 1 (echo ERROR: OpenBLAS install failed & exit /b 1)
echo   install OK

echo === reshape into MLX layout ===
if exist "%DST%" (
  set "EMPTYDIR=%TEMP%\bja_empty_build"
  if not exist "%EMPTYDIR%" mkdir "%EMPTYDIR%" >nul 2>&1
  robocopy "%EMPTYDIR%" "%DST%" /MIR /NFL /NDL /NJH /NJS /NC /NS >nul 2>&1
  rmdir /s /q "%DST%" >nul 2>&1
)
mkdir "%DST%\include" "%DST%\lib" "%DST%\bin"
copy /y "%OUT%\include\openblas\*.h" "%DST%\include\" >nul
if errorlevel 1 (echo ERROR: header copy failed & exit /b 1)
copy /y "%OUT%\lib\openblas.lib" "%DST%\lib\libopenblas.lib" >nul
if errorlevel 1 (echo ERROR: lib copy failed & exit /b 1)
copy /y "%OUT%\bin\openblas.dll" "%DST%\bin\libopenblas.dll" >nul
if errorlevel 1 (echo ERROR: dll copy failed & exit /b 1)

REM mlx.dll's import table names "openblas.dll" (the name the source build
REM exports), while the prebuilt-zip layout uses "libopenblas.dll". Ship both so
REM the link-time import and install-time RUNTIME_DEPENDENCIES both resolve.
copy /y "%OUT%\bin\openblas.dll" "%DST%\bin\openblas.dll" >nul

:verify
echo.
echo === result ===
echo   root : %DST%
echo   -- include --
dir /b "%DST%\include" 2>nul
echo   -- lib --
dir /b "%DST%\lib" 2>nul
echo   -- bin --
dir /b "%DST%\bin" 2>nul
echo === DONE ===
