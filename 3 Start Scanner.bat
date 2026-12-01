@echo off
title F^&O Scanner
cd /d "%~dp0"
call _bootstrap.bat
if errorlevel 1 goto :stop
if "%PORT%"=="" set PORT=8778
rem tools\launch.py opens the browser once the scanner is actually answering
rem (opening it first showed "This site can't be reached"), and explains it
rem plainly if another copy is already running on this port.
"%SCANPY%" tools\launch.py
:stop
echo.
pause
