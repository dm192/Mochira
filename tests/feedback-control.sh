#!/bin/bash
# Invoked only from the disposable Wayland test sessions. Exercise both
# transitions before comparing actual widget deliveries against stock.
set -eu
[[ $HOME == "$XDG_RUNTIME_DIR" && -d "$HOME/.config" ]]
case "$1" in
    mutter) flag="$HOME/.config/osu-outline/native-click.off" ;;
    kwin) flag="$HOME/.config/mochira-kwin/feedback.off" ;;
    *) exit 2 ;;
esac
ack="$XDG_RUNTIME_DIR/mochira-$1-$2"
wait_for_state() {
    for i in {1..100}; do
        if [[ -f "$ack" && $(cat "$ack") == "$1" ]]; then return; fi
        sleep .05
    done
    echo "No compositor acknowledgement for state $1" >&2
    exit 1
}
wait_for_state 1
touch "$flag"
wait_for_state 0
unlink "$flag"
wait_for_state 1

python3 tests/profile.py "$1" "$2"
