#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 windows/build.py
"${MINGW_CC:-x86_64-w64-mingw32-gcc}" -Wall -Wextra -O2 -s -mwindows windows/pulse.c \
    -o dist/Windows/OsuPulse.exe -lgdi32 -lshell32 -lm
python3 tests/windows.py
