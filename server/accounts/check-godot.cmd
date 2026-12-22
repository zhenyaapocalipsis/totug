@echo off
setlocal
rem Keep every test save and log away from the owner's actual Godot data.
for %%I in ("%~dp0..\..\engine\test_appdata\accounts-stage-%RANDOM%") do set "APPDATA=%%~fI"
"C:\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%~dp0..\..\engine\godot" --script %*
exit /b %errorlevel%
