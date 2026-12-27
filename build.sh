#!/usr/bin/env bash
# Export a debug APK of the app, without opening the editor
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
apk="$root/build/app.apk"
mkdir -p "$root/build"
touch "$root/build/.gdignore"
# Godot names its temporary APK by the current second, so parallel exports collide.
exec 9>"$root/build/.lock"
flock 9
rm -f "$apk"
godot="${GODOT:-$HOME/.local/bin/godot}"
"$root/recorder_plugin/build.sh"
template=()
# The recorder add-on needs Godot's Gradle build, which uses this template.
[ -d "$root/app/android/build" ] || template=(--install-android-build-template)
# Close the lock for Godot (9>&-): it starts an adb server, which would keep it.
# Gradle stays in memory, with 1.7 GB, for three hours after a build unless told otherwise.
export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.daemon.idletimeout=60000"
"$godot" --headless --path "$root/app" --import 9>&-
"$godot" --headless --path "$root/app" "${template[@]}" --export-debug Android "$apk" 9>&-
test -s "$apk" # Godot can report export errors without a failing exit code.
echo "Built $apk"
