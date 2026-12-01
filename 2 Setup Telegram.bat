@echo off
title Setup Telegram
cd /d "%~dp0"
call _bootstrap.bat
if errorlevel 1 goto :stop
"%SCANPY%" tools\setup_telegram.py
:stop
echo.
pause
