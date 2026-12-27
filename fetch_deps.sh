#!/usr/bin/env bash
# Download the large files that are kept out of Git: the GDMP face tracking
# plugin (MIT) and Google's MediaPipe face, body and hand models (Apache 2.0).
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/gdmp.zip" https://github.com/j20001970/GDMP/releases/download/v0.6/GDMP-v0.6.zip
curl -fsSL --retry 3 -o "$tmp/face_landmarker.task" https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task
curl -fsSL --retry 3 -o "$tmp/pose_landmarker_lite.task" https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/1/pose_landmarker_lite.task
curl -fsSL --retry 3 -o "$tmp/hand_landmarker.task" https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/1/hand_landmarker.task
(cd "$tmp" && sha256sum -c <<'SUMS'
778f9a883adb8ed3a51ff41009a8cbc849e1659c8b75858d1783c8d3586838b3  gdmp.zip
64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff  face_landmarker.task
59929e1d1ee95287735ddd833b19cf4ac46d29bc7afddbbf6753c459690d574a  pose_landmarker_lite.task
fbc2a30080c3c557093b5ddfc334698132eb341044ccee322ccf8bcf3607cde1  hand_landmarker.task
SUMS
)
# Keep the Linux library for this computer's processor only.
case "$(uname -m)" in
	aarch64 | arm64) other=x86_64 ;;
	*) other=arm64 ;;
esac
unzip -qo "$tmp/gdmp.zip" 'addons/GDMP/*' -x '*/GDMP.ios.xcframework/*' '*.wasm' '*macos*' '*windows*' \
	"*/$other/libGDMP.linux.so" '*/x86_64/libGDMP.android.so' -d "$root/app"
mkdir -p "$root/app/tracking"
cp "$tmp"/*.task "$root/app/tracking/"
echo "Dependencies ready."
