#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/dist/Mochira.app"
binary="$app/Contents/MacOS/Mochira"
# Give a running copy time to restore its session cursors before rebuilding.
if pgrep -fx "$binary" >/dev/null; then
    swift -e '
        import AppKit
        let path = CommandLine.arguments.last!
        for app in NSWorkspace.shared.runningApplications where app.executableURL?.path == path {
            guard app.terminate() else { exit(1) }
        }' "$binary"
    for i in {1..50}; do
        pgrep -fx "$binary" >/dev/null || break
        sleep 0.1
    done
    if pgrep -fx "$binary" >/dev/null; then exit 1; fi
fi
python3 platforms/macos/build.py
case "${1:-run}" in
    --debug) exec lldb -- "$binary" ;;
    run|--verify|--logs|--telemetry) open -n "$app" ;;
    *) exit 2 ;;
esac
case "${1:-run}" in
    --verify) sleep 2; pgrep -fx "$binary" ;;
    --logs) exec log stream --info --predicate 'process == "Mochira"' ;;
    --telemetry) exec log stream --info --predicate 'subsystem == "io.github.dm192.Mochira"' ;;
esac
