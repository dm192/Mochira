@echo off
setlocal
cd /d "%~dp0.."
if exist "%ProgramFiles%\Inkscape\bin\inkscape.exe" set "PATH=%ProgramFiles%\Inkscape\bin;%PATH%"
py -3 windows\build.py || exit /b 1
gcc -Wall -Wextra -O2 -s -mwindows windows\pulse.c -o dist\Windows\OsuPulse.exe -lgdi32 -lshell32 -lm || exit /b 1
py -3 tests\windows.py || exit /b 1
gcc -Wall -Wextra -Werror -O2 tests\pulse.c -lm -o dist\pulse-test.exe || exit /b 1
py -3 tests\pulse.py dist\pulse-test.exe || exit /b 1
py -3 -m zipfile -c dist\Osu-Outline-Windows.zip dist\Windows || exit /b 1
echo Output: %CD%\dist\Windows
