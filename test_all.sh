#!/usr/bin/env bash
# Run every desktop test, several at a time: ./test_all.sh [HOW_MANY_AT_ONCE]
# Logs and pictures go to build/test/. The photos and characters they need are in
# build/test_files/; NOTES.md says where those come from.
set -uo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
at_once="${1:-3}"
files="$root/build/test_files"
out="$root/build/test"
mkdir -p "$out"
for file in alicia.vrm seed.vrm fist.jpg thumb_up.jpg victory.jpg pointing_up.jpg portrait.jpg woman_hands.jpg multi_objects.jpg person.png; do
	[ -s "$files/$file" ] || { echo "build/test_files/$file is missing; see NOTES.md." >&2; exit 1; }
done
# New scripts are unknown until an import.
timeout 90 "${GODOT:-$HOME/.local/bin/godot}" --headless --path "$root/app" --import > "$out/import.log" 2>&1
export root out

run() { # NAME [arguments]
	local name="$1" began=$EPOCHREALTIME status=0 result
	shift
	if [ "$name" = recorder ]; then
		"$root/recorder_plugin/test.sh" > "$out/$name.log" 2>&1 || status=$?
	else
		"$root/test.sh" "$name" "$@" > "$out/$name.log" 2>&1 || status=$?
	fi
	# A script error does not always end a test, but is never fine.
	if [ "$status" != 0 ] || grep -qE '^BAD|SCRIPT ERROR|Parse Error' "$out/$name.log" \
			|| { [ "$name" != synthetic ] && ! grep -q '^PASS' "$out/$name.log"; }; then
		result=FAIL
	else
		result=PASS
	fi
	printf '%s  %-16s %5.1f s\n' "$result" "$name" "$(awk -v a="$began" -v b="$EPOCHREALTIME" 'BEGIN { print b - a }')"
	[ "$result" = PASS ] && return
	grep -E '^BAD|SCRIPT ERROR|Parse Error|^FAIL' "$out/$name.log" | head -12 | sed 's/^/      /'
	echo "      Exit code $status, full log: build/test/$name.log"
	return 1
}
export -f run

# The longest first. Arguments are separated by tabs.
v="$files/alicia.vrm	$files/seed.vrm"
printf '%s\n' \
	"filming_test	$out/filming.png" \
	"controls_test	$out/controls.png" \
	"camera_test" \
	"gaze_test	$out/gaze.png	$files/woman_hands.jpg	$v" \
	"landing_test	$out/landing.png	$v" \
	"characters_test	$out/characters.png	$v" \
	"hands_test	$out/hands.png	$files	$v" \
	"legs_test	$out/legs.png	$v" \
	"arms_test	$out/arms.png	$v" \
	"behind_test	$out/behind.png	$v" \
	"faces_test	$out/faces.png	$v" \
	"recover	$files/portrait.jpg" \
	"nobody_test	$files	$files/multi_objects.jpg" \
	"synthetic	$out/synthetic.png	$files/person.png" \
	"shrug_test	$out/shrug.png	$files	$v" \
	"delay_test" \
	"arm_check_test" \
	"overlay_test	$out/overlay.png	$files/person.png	$files/woman_hands.jpg" \
	"light_test	$out/light.png	$files/person.png" \
	"recorder" \
	| xargs -d '\n' -P "$at_once" -I{} bash -c 'IFS=$'"'\t'"' read -ra words <<< "$1"; run "${words[@]}"' _ {}
status=$?
[ "$status" = 0 ] && echo "All tests passed in $SECONDS s." || echo "Some tests failed, after $SECONDS s."
exit $((status != 0))
