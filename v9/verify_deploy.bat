@echo off
REM Final verification of the deployed v9 build.
setlocal
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1

set "DEPLOY=D:\src\ollama_build\v9\out"
set "OK=0"

echo ============================================================
echo  Deployed artifact check
echo ============================================================
echo.

echo -- ollama.exe --
if exist "%DEPLOY%\ollama.exe" (
  for %%F in ("%DEPLOY%\ollama.exe") do echo   OK  %%~zF bytes
) else (
  echo   MISSING
  set OK=1
)

echo.
echo -- cuda_v13 backend --
if exist "%DEPLOY%\lib\ollama\cuda_v13\ggml-cuda.dll" (
  for %%F in ("%DEPLOY%\lib\ollama\cuda_v13\ggml-cuda.dll") do echo   OK  ggml-cuda.dll %%~zF bytes
) else (
  echo   MISSING ggml-cuda.dll
  set OK=1
)

echo.
echo -- mlx_cuda_v13 backend --
for %%N in (mlx.dll mlxc.dll ollama_xgrammar.dll openblas.dll) do (
  if exist "%DEPLOY%\lib\ollama\mlx_cuda_v13\%%N" (
    for %%F in ("%DEPLOY%\lib\ollama\mlx_cuda_v13\%%N") do echo   OK  %%N %%~zF bytes
  ) else (
    echo   MISSING %%N
    set OK=1
  )
)

echo.
echo -- mlx.dll unresolved dependencies --
dumpbin /nologo /dependents "%DEPLOY%\lib\ollama\mlx_cuda_v13\mlx.dll" 2>nul | findstr /I ".dll" > "%TEMP%\mlxdeps.txt"
set MISS=0
for /f "tokens=1" %%D in ('type "%TEMP%\mlxdeps.txt"') do (
  set "FOUND=0"
  if exist "%DEPLOY%\lib\ollama\mlx_cuda_v13\%%D" set "FOUND=1"
  if exist "%DEPLOY%\lib\ollama\%%D" set "FOUND=1"
  if exist "C:\Windows\System32\%%D" set "FOUND=1"
  if "!FOUND!"=="0" (
    echo   NOT FOUND: %%D
    set MISS=1
  )
)
if "%MISS%"=="0" echo   all dependencies resolvable

echo.
echo ============================================================
if "%OK%"=="0" (echo  ARTIFACTS OK) else (echo  ARTIFACTS INCOMPLETE)
echo ============================================================
echo === DONE ===
