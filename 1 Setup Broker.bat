@echo off
title Setup Broker
cd /d "%~dp0"
call _bootstrap.bat
if errorlevel 1 goto :stop
"%SCANPY%" tools\setup_broker.py
:stop
echo.
pause
