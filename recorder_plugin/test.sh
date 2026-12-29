#!/usr/bin/env bash
# Test the parts of the recorder that can run on this computer.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
jdk="${JAVA_HOME:-$HOME/.local/opt/jdk-17}/bin"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failed=0
"$jdk/javac" -d "$tmp" "$here/src/dev/luminate/recorder/FramePacer.java" "$here/test/FramePacerTest.java" \
	&& timeout 30 "$jdk/java" -cp "$tmp" dev.luminate.recorder.FramePacerTest || failed=1
timeout 30 python3 "$here/test/test_shader.py" || failed=1
[ "$failed" = 0 ] && echo PASS || echo FAIL
exit "$failed"
