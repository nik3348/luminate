#!/usr/bin/env bash
# Run a desktop test: ./test.sh legs_test /absolute/out.png [more arguments]
# Its window opens on a hidden display if Xvfb is installed, and otherwise in the
# middle of the second monitor, out of the user's way. LUMINATE_SCREEN=0 shows it on the
# first monitor, and LUMINATE_SCREEN=1 on the second. Each test has its own data folder in
# build/test/data/, so it cannot touch the user's settings or another test's.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
name="${1:?usage: ./test.sh NAME [arguments], with NAME from app/test/}"
shift
export XDG_DATA_HOME="$root/build/test/data/$name"
mkdir -p "$XDG_DATA_HOME"
exec 9>"$XDG_DATA_HOME/.lock"
flock -w 60 9 || { echo "$name is already running." >&2; exit 1; }
if [ -z "${LUMINATE_SCREEN:-}" ] && command -v Xvfb >/dev/null; then
	number="$XDG_DATA_HOME/display"
	: > "$number"
	# WSL keeps the usual folder for display sockets read-only, hence "local". Closing
	# 9 keeps it from holding the lock.
	Xvfb -displayfd 8 -screen 0 800x1300x24 -nolisten unix -listen local 8>"$number" 9>&- >/dev/null 2>&1 &
	hidden=$!
	trap 'kill "$hidden" 2>/dev/null || true' EXIT
	for _ in {1..100}; do [ -s "$number" ] && break; sleep 0.05; done
	[ -s "$number" ] || { echo "The hidden display did not start." >&2; exit 1; }
	DISPLAY=":$(cat "$number")"
	export DISPLAY
	unset WAYLAND_DISPLAY
	LUMINATE_SCREEN=0
fi
timeout 100 "${GODOT:-$HOME/.local/bin/godot}" --path "$root/app" --screen "${LUMINATE_SCREEN:-1}" \
	--rendering-driver opengl3 --audio-driver Dummy --resolution 540x1206 "res://test/$name.tscn" -- "$@"
