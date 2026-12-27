#!/usr/bin/env bash
# Export a debug APK without opening the editor: ./build.sh hello|camera_test|app
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
name="${1:?usage: ./build.sh hello|camera_test|app}"
apk="$root/build/$name.apk"
mkdir -p "$root/build"
touch "$root/build/.gdignore"
# Godot names its temporary APK by the current second, so parallel exports collide.
exec 9>"$root/build/.lock"
flock 9
rm -f "$apk"
godot="${GODOT:-$HOME/.local/bin/godot}"
template=()
if [ "$name" = app ]; then
	"$root/recorder_plugin/build.sh"
	# The recorder add-on needs Godot's Gradle build, which uses this template.
	[ -d "$root/app/android/build" ] || template=(--install-android-build-template)
fi
# Close the lock for Godot (9>&-): it starts an adb server, which would keep it.
# Gradle stays in memory, with 1.7 GB, for three hours after a build unless told otherwise.
export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.daemon.idletimeout=60000"
"$godot" --headless --path "$root/$name" --import 9>&-
"$godot" --headless --path "$root/$name" "${template[@]}" --export-debug Android "$apk" 9>&-
test -s "$apk" # Godot can report export errors without a failing exit code.
echo "Built $apk"
