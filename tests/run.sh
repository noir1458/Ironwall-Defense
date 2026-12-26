#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
./Play.command --headless --script res://tests/rules.gd
if [ "${1:-}" != "--headless" ]; then
    ./Play.command --fixed-fps 64 --disable-vsync --audio-driver Dummy --script res://tests/play.gd -- --heroes "$@"
fi
