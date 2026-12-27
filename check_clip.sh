#!/usr/bin/env bash
# Check a recording's format, frame rate, gaps and sound timing: ./check_clip.sh FILE
# Prints "ok" or "BAD" for each check, and exits with the number of BAD ones.
set -euo pipefail
file="${1:?usage: ./check_clip.sh FILE}"
[ -s "$file" ] || { echo "No such clip: $file" >&2; exit 100; }

field() { ffprobe -v error -select_streams "$1" -show_entries "stream=$2" -of default=nw=1:nk=1 "$file" | head -1; }
times() { ffprobe -v error -select_streams "$1" -show_entries packet=pts_time,duration_time -of csv=p=0 "$file" | sort -t, -g; }

{
	echo "video $(field v:0 codec_name) $(field v:0 width) $(field v:0 height)"
	echo "audio $(field a:0 codec_name) $(field a:0 sample_rate)"
	times v:0 | sed 's/^/v,/'
	times a:0 | sed 's/^/a,/'
} | awk -F, '
	function check(ok, text) { print (ok ? "ok   " : "BAD  ") text; bad += !ok }
	/^video/ { split($0, video, " "); next }
	/^audio/ { split($0, audio, " "); next }
	{
		if (!($1 in first)) first[$1] = $2
		else if ($1 == "v" && $2 - last[$1] > gap) { gap = $2 - last[$1]; at = last[$1] }
		last[$1] = $2; end[$1] = $2 + $3; count[$1]++
	}
	END {
		check(video[2] == "h264" && video[3] == 1080, "video is " video[2] ", " video[3] "x" video[4])
		if (count["v"] < 2) { check(0, "has fewer than two frames"); exit bad }
		rate = (count["v"] - 1) / (last["v"] - first["v"])
		check(rate >= 28, sprintf("%.1f frames a second over %.1f s", rate, last["v"] - first["v"]))
		check(gap <= 0.2, sprintf("longest gap between frames is %.0f ms, at %.1f s", gap * 1000, at))
		check(audio[2] == "aac" && audio[3] == 48000, "sound is " (audio[2] ? audio[2] ", " audio[3] " Hz" : "missing"))
		if (count["a"]) {
			start = first["a"] - first["v"]; length_off = (end["a"] - first["a"]) - (end["v"] - first["v"])
			check(start * start <= 0.01, sprintf("sound starts %.0f ms after the picture", start * 1000))
			check(length_off * length_off <= 0.09, sprintf("sound is %.0f ms longer than the picture", length_off * 1000))
		}
		exit bad
	}'
