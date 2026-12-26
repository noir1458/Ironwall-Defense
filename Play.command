#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ -n "${GODOT_BIN:-}" ]; then
    engine="$GODOT_BIN"
elif [ -x "$HOME/Applications/Godot.app/Contents/MacOS/Godot" ]; then
    engine="$HOME/Applications/Godot.app/Contents/MacOS/Godot"
elif [ -x /Applications/Godot.app/Contents/MacOS/Godot ]; then
    engine=/Applications/Godot.app/Contents/MacOS/Godot
else
    engine=godot
fi
exec "$engine" --path "$PWD" "$@"
