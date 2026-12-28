#!/usr/bin/env bash
# Download the photos and characters that ./test_all.sh needs to build/test_files/.
# They are MediaPipe's test photos, Alicia Solid (from godot-vrm) and Seed-san (from
# the VRM specification), each under its own terms. Needs ffmpeg.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
out="$root/build/test_files"
photos=https://storage.googleapis.com/mediapipe-assets
mkdir -p "$out"
touch "$root/build/.gdignore"
for photo in portrait fist thumb_up victory pointing_up male_full_height_hands woman_hands multi_objects; do
	curl -fsSL --retry 3 -o "$out/$photo.jpg" "$photos/$photo.jpg"
done
# As tall as a phone's picture, with the person at the bottom.
ffmpeg -v error -y -i "$out/male_full_height_hands.jpg" -vf "pad=iw:iw*16/9:0:oh-ih:color=0xb8b0a8" "$out/person.png"
curl -fsSL --retry 3 -o "$out/alicia.vrm" https://raw.githubusercontent.com/V-Sekai/godot-vrm/master/vrm_samples/AliciaSolid_vrm-0.51.vrm
curl -fsSL --retry 3 -o "$out/seed.vrm" https://raw.githubusercontent.com/vrm-c/vrm-specification/master/samples/Seed-san/vrm/Seed-san.vrm
echo "Test files ready."
