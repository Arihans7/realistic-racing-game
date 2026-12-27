@echo off
rem Starts the racing game. Godot 4.8 lives outside this folder on purpose (this folder is inside OneDrive).
set GODOT=%USERPROFILE%\godot-4.8\Godot_v4.8-stable_win64.exe
if not exist "%GODOT%" (
  echo Godot was not found at %GODOT%
  echo Download Godot 4.8 for Windows from https://godotengine.org and unpack it there.
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0."
