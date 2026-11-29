@echo off
godot --path "%~dp0."
if errorlevel 1 (
    echo.
    echo Godot 4 n'a pas ete trouve dans le PATH.
    echo Installe-le avec : winget install GodotEngine.GodotEngine
    pause
)
