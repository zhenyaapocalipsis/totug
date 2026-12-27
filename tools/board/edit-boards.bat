@echo off
setlocal
set "editor=%~dp0board_editor.gd"
set "project=%~dp0....enginegodot"
set "godot=C:\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%godot%" (
    echo Godot executable missing: "%godot%"
    pause
    exit /b 1
)
start "" "%godot%" --windowed --path "%project%" --script "%editor%"
