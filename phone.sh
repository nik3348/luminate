#!/usr/bin/env bash
# Build, install and launch on the phone, then show the app's log.
#   ./phone.sh connect [IP:PORT]        connect, and remember the address
#   ./phone.sh app                      build, install, launch, 15 s of log
#   ./phone.sh update                   test and build app at once; install only if both work
#   ./phone.sh install app              the same without building
#   ./phone.sh logs app [SECONDS]       recent log, then SECONDS more (default 0)
#   ./phone.sh clip [COUNT]             copy the newest recordings (default 1) to build/clips/
# "app" can also be "hello" or "camera_test". A USB phone is preferred to Wi-Fi.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
saved="$root/build/phone_address" # build/ is ignored by Git.
adb="${ADB:-$HOME/.local/bin/adb}"

die() { echo "$*" >&2; exit 1; }
# Every adb call gets a time limit: adb waits forever for a missing phone.
phone() { local limit="$1"; shift; timeout "$limit" "$adb" -s "$serial" "$@"; }

connect() {
	serial="$(timeout 10 "$adb" devices | awk '$2 == "device" && $1 !~ /:/ && $1 !~ /^emulator/ { print $1; exit }')"
	if [ -n "$serial" ] && [ -z "${1:-}" ]; then
		echo "Phone connected by USB."
		return
	fi
	serial="${1:-}"
	if [ -z "$serial" ] && [ -f "$saved" ]; then serial="$(cat "$saved")"; fi
	[ -n "$serial" ] || die "No phone address yet. Run: ./phone.sh connect IP:PORT"
	# "adb connect" can report success on failure, so ask the phone itself.
	timeout 10 "$adb" connect "$serial" >/dev/null 2>&1 || true
	[ "$(phone 5 get-state 2>/dev/null || true)" = device ] || die "Cannot reach the phone at $serial.
Check that it is awake with Wireless debugging on. The port changes when that
restarts: ./phone.sh connect IP:PORT (from the main Wireless debugging screen)"
	mkdir -p "$root/build"
	echo "$serial" > "$saved"
	echo "Phone connected at $serial."
}

pick() {
	name="${1:-}"
	case "$name" in
		app) package=dev.lumi.app ;;
		hello) package=dev.lumi.hello ;;
		camera_test) package=dev.lumi.cameratest ;;
		*) die "Expected app, hello or camera_test, not '$name'." ;;
	esac
}

pid_of() { phone 5 shell pidof "$package" 2>/dev/null | tr -d '\r' || true; }

install_and_launch() {
	[ -s "$root/build/$name.apk" ] || die "build/$name.apk is missing. Build it first."
	phone 300 install -r "$root/build/$name.apk" | tail -1
	phone 15 shell am start -S -W -n "$package/com.godot.game.GodotAppLauncher" | grep -E 'Status|Error' || true
}

logs() {
	local seconds="$1" pid
	pid="$(pid_of)"
	if [ -z "$pid" ]; then
		echo "$package is not running. Recent crash reports:"
		phone 10 logcat -d -b crash -t 60
		return 1
	fi
	sleep "$seconds"
	phone 10 logcat -d --pid="$pid" -s godot:V LumiRecorder:V AndroidRuntime:E | tail -60
	[ "$(pid_of)" = "$pid" ] || { echo "$package stopped or restarted. Crash reports:"; phone 10 logcat -d -b crash -t 60; return 1; }
}

# Copies the newest recordings here. Ask their owner first.
clip() {
	local count="$1" folder=/sdcard/Movies/Lumi file files
	[[ "$count" =~ ^[1-9][0-9]*$ ]] || die "How many clips? Not \"$count\"."
	mapfile -t files < <(phone 10 shell "ls -t $folder/*.mp4 2>/dev/null | head -$count" | tr -d '\r')
	[ "${#files[@]}" -gt 0 ] || die "No recordings in Movies/Lumi."
	mkdir -p "$root/build/clips"
	for file in "${files[@]}"; do
		phone 120 pull "$file" "$root/build/clips/" >/dev/null
		echo "build/clips/$(basename "$file")"
	done
}

# Tests and builds, at the same time on a larger computer, then installs without opening the app: its owner
# may be using the phone.
update() {
	local tests=0 build=0 tester
	mkdir -p "$root/build"
	# New scripts are unknown until an import. Once here, so the two do not both do it.
	timeout 90 "${GODOT:-$HOME/.local/bin/godot}" --headless --path "$root/app" --import > "$root/build/import.log" 2>&1 || true
	if [ "$(nproc)" -le 4 ]; then # Together they would make the tests run out of time.
		"$root/test_all.sh" 1 || tests=$?
		"$root/build.sh" app > "$root/build/app.log" 2>&1 || build=$?
	else
		"$root/test_all.sh" 2 & # The build needs memory too.
		tester=$!
		"$root/build.sh" app > "$root/build/app.log" 2>&1 || build=$?
		wait "$tester" || tests=$?
	fi
	[ "$build" = 0 ] || { grep -E 'error:|FAILED' "$root/build/app.log" | tail -20; die "Build failed, nothing installed. Full log: build/app.log"; }
	[ "$tests" = 0 ] || die "Nothing installed, because of the failed tests."
	connect # Godot may have stopped adb when it exited.
	phone 300 install -r "$root/build/app.apk" | tail -1
}

case "${1:-}" in
	update) pick app; connect; update ;;
	connect) connect "${2:-}" ;;
	install) pick "${2:-}"; connect; install_and_launch; logs 15 ;;
	logs) pick "${2:-}"; connect; logs "${3:-0}" ;;
	clip) connect; clip "${2:-1}" ;;
	app | hello | camera_test)
		pick "$1"
		connect # Before the build, so a missing phone fails at once.
		mkdir -p "$root/build"
		if ! "$root/build.sh" "$name" > "$root/build/$name.log" 2>&1; then
			grep -E 'ERROR|error:|FAILED' "$root/build/$name.log" | tail -20 || true
			die "Build failed. Full log: build/$name.log"
		fi
		echo "Built build/$name.apk"
		connect # Godot may have stopped adb when it exited.
		install_and_launch
		logs 15
		;;
	*) sed -n '2,9s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
