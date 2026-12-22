@echo off
setlocal
for %%I in ("%~dp0..\..\engine\test_appdata\accounts-ui") do set "APPDATA=%%~fI"
"C:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "%~dp0..\..\engine\godot" --windowed --resolution 960x540 --rendering-method gl_compatibility --script res://tests/accounts_ui.gd
exit /b %errorlevel%
