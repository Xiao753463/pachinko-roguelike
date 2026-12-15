@echo off
chcp 65001 >nul
title Pachinko Web - Local Preview
cd /d "%~dp0"

where python >nul 2>nul
if %errorlevel%==0 (
    echo Serving on http://localhost:8123/   ^(Ctrl+C to stop^)
    start "" http://localhost:8123/
    python -m http.server 8123
    goto :eof
)

where py >nul 2>nul
if %errorlevel%==0 (
    echo Serving on http://localhost:8123/   ^(Ctrl+C to stop^)
    start "" http://localhost:8123/
    py -m http.server 8123
    goto :eof
)

echo Python not found.
echo Install Python from https://www.python.org/downloads/  (tick "Add to PATH"),
echo or run:  npx serve .
echo Then open http://localhost:8123/
pause