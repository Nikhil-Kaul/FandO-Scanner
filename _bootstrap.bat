@echo off
rem Creates the Python environment on first run. Sets SCANPY to the
rem interpreter the other scripts should use.
cd /d "%~dp0"
rem UTF-8 everywhere: without it Windows Python writes the console and piped
rem output in the ANSI code page, and the first arrow or dash is an error.
set "PYTHONUTF8=1"
set "PYTHONIOENCODING=utf-8"

rem Double-clicking a file INSIDE the zip runs it from a temporary copy that
rem Windows deletes again: the setup would vanish, and the other files are
rem not even there. Catch it and say what to do.
echo "%~dp0" | findstr /i /c:"\AppData\Local\Temp" >nul
if not errorlevel 1 goto :inzip

set "SCANPY=%~dp0.venv\Scripts\python.exe"
rem An interpreter on its own is not a finished setup. If pip was interrupted
rem -- window closed, network dropped -- python.exe exists but the packages do
rem not, and the scanner would then die with a raw ModuleNotFoundError. Check
rem that it can actually import what it needs before declaring setup done.
if exist "%SCANPY%" (
  "%SCANPY%" -c "import fastapi, uvicorn, yaml, requests" >nul 2>&1
  if not errorlevel 1 exit /b 0
  echo.
  echo   The setup from last time did not finish. Completing it now.
  echo.
)

set "PYEXE="
rem The py launcher is the reliable one on Windows. Plain "python" is often
rem the Microsoft Store stub, which prints an advert and fails. With several
rem versions installed, take a tested one first: every package the scanner
rem needs has a ready-made Windows build for 3.9 to 3.14.
for %%V in (3.13 3.12 3.14 3.11 3.10 3.9) do (
  if not defined PYEXE (
    py -%%V -c "import sys" >nul 2>&1
    if not errorlevel 1 set "PYEXE=py -%%V"
  )
)
if not defined PYEXE (
  py -3 -c "import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)" >nul 2>&1
  if not errorlevel 1 set "PYEXE=py -3"
)
if not defined PYEXE (
  python -c "import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)" >nul 2>&1
  if not errorlevel 1 set "PYEXE=python"
)
if not defined PYEXE (
  echo.
  echo   Python is not installed, is older than 3.9, or Windows is pointing
  echo   at the Microsoft Store placeholder instead of the real thing.
  echo.
  echo   1. Download Python 3.13 or 3.14 from  https://www.python.org/downloads/windows/
  echo   2. On the FIRST install screen, tick "Add python.exe to PATH"
  echo   3. Close this window, open it again, and run this file
  echo.
  exit /b 1
)

echo.
echo   First run: building the Python environment with %PYEXE%.
echo   About 20 packages, roughly 15 MB. One to three minutes is normal.
echo   You will see each one download. Do not close this window.
echo.
%PYEXE% -m venv .venv
if not exist "%SCANPY%" (
  echo.
  echo   Could not create the Python environment.
  echo   Try running this in Command Prompt to see the error:
  echo       %PYEXE% -m venv .venv
  echo.
  exit /b 1
)
rem Deliberately NOT redirected. Hiding pip behind a log file made the
rem window look frozen for minutes with nothing to show it was alive.
"%SCANPY%" -m pip install --upgrade pip
"%SCANPY%" -m pip install -r requirements.txt
if errorlevel 1 (
  echo.
  echo   Installing the dependencies failed. The error is above.
  echo   Most often this is no internet, or a company network blocking pip.
  echo.
  exit /b 1
)
echo.
echo   Setup complete.
exit /b 0

:inzip
echo.
echo   This is running from INSIDE the zip file, which does not work.
echo.
echo   1. Close this window
echo   2. Right-click FnO-Scanner-Windows.zip and choose "Extract All..."
echo   3. Open the extracted fno-scanner folder and run the files from there
echo.
exit /b 1
