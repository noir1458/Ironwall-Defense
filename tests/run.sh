#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ "${1:-}" = "--trial" ]; then
    shift
    exec ./Play.command --headless --script res://tests/trial.gd -- "$@"
fi
if [ "${1:-}" = "--balance" ]; then
    exec ./Play.command --headless --script res://tests/balance.gd
fi
case "${1:-}" in
    --fast|--benchmark|--evolution)
        exec ./Play.command --headless --script res://tests/balance.gd -- "$@" ;;
    --survival)
        shift
        exec ./Play.command --headless --script res://tests/survival.gd -- "$@" ;;
    --tune)
        shift
        if [ "${1:-}" = "team" ]; then
            shift
            exec ./Play.command --headless --script res://tests/team.gd -- "$@"
        fi
        exec ./Play.command --headless --script res://tests/tune.gd -- "$@" ;;
    --bot)
        shift
        exec ./Play.command --headless --script res://tests/bot.gd -- "$@" ;;
esac
if [ "${1:-}" = "--effects" ]; then
    exec ./Play.command --headless --script res://tests/effects.gd
fi
if [ "${1:-}" = "--campaign" ]; then
    exec ./Play.command --fixed-fps 20 --disable-vsync --audio-driver Dummy --script res://tests/play.gd -- "$@"
fi
./Play.command --headless --script res://tests/rules.gd
if [ "${1:-}" != "--headless" ]; then
    ./Play.command --fixed-fps 64 --disable-vsync --audio-driver Dummy --script res://tests/play.gd -- --heroes "$@"
fi
