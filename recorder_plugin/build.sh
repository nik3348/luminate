#!/usr/bin/env bash
# Compile the recorder add-on into app/addons/luminate_recorder/luminate_recorder.aar.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
out="$root/app/addons/luminate_recorder/luminate_recorder.aar"
if [ -f "$out" ] && [ -z "$(find "$here" -type f -newer "$out")" ]; then
	exit 0
fi
jdk="${JAVA_HOME:-$HOME/.local/opt/jdk-17}/bin"
android="${ANDROID_HOME:-$HOME/Android/Sdk}/platforms/android-36/android.jar"
templates="$HOME/.local/share/godot/export_templates/4.8.stable/android_source.zip"
godot="$root/build/godot-lib-4.8/classes.jar"
if [ ! -f "$godot" ]; then
	mkdir -p "$(dirname "$godot")"
	unzip -qo -j "$templates" libs/release/godot-lib.template_release.aar -d "$(dirname "$godot")"
	unzip -qo "$(dirname "$godot")/godot-lib.template_release.aar" classes.jar -d "$(dirname "$godot")"
	rm "$(dirname "$godot")/godot-lib.template_release.aar"
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/classes" "$tmp/aar"
"$jdk/javac" -nowarn --release 17 -cp "$android:$godot" -d "$tmp/classes" $(find "$here/src" -name '*.java')
"$jdk/jar" cf "$tmp/aar/classes.jar" -C "$tmp/classes" .
cp "$here/AndroidManifest.xml" "$tmp/aar/"
touch "$tmp/aar/R.txt"
"$jdk/jar" cfM "$out" -C "$tmp/aar" .
echo "Built $out"
