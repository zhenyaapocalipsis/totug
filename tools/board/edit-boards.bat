@echo off
setlocal
set "editor=%~dp0board_editor.gd"
for %%I in ("%~dp0..\..\engine\godot") do set "project=%%~fI"
set "godot=C:\godot\Godot_v4.7.2-stable_win64_console.exe"
set "log=%~dp0work\board_editor.log"
if not exist "%godot%" (
    echo Godot executable missing: "%godot%"
    pause
    exit /b 1
)
if not exist "%project%\project.godot" (
    echo Godot project missing: "%project%\project.godot"
    pause
    exit /b 1
)
if not exist "%~dp0work" mkdir "%~dp0work"
"%godot%" --windowed --rendering-method gl_compatibility --path "%project%" --script "%editor%" --log-file "%log%" %*
set "result=%errorlevel%"
if not "%result%"=="0" (
    echo Board editor exited with error %result%.
    echo Log: "%log%"
    pause
)
exit /b %result%
