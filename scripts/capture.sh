#!/usr/bin/env bash
set -euo pipefail

# Renders one frame of a scene in a window and saves it as a PNG.
# The headless gate cannot compile shaders, so this run is the shader gate:
# a shader error appears in the log as "SHADER ERROR:" while Godot still exits 0.
#
# Usage: capture.sh <scene> <output.png> [scene options...]
# Example: capture.sh res://scenes/sheet_preview.tscn build/capture/fresh.png --moisture=1.0

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_dir"
if [[ $# -lt 2 ]]; then
	echo "FAIL: usage is capture.sh <scene> <output.png> [scene options...]" >&2
	exit 1
fi
scene="$1"
output="$2"
shift 2

godot_bin="${GODOT_BIN:-godot}"
expected_version="$(tr -d '[:space:]' <.godot-version)"
actual_version="$("$godot_bin" --headless --version)"
if [[ $actual_version != "$expected_version" ]]; then
	echo "FAIL: Godot version must be $expected_version (found $actual_version)" >&2
	exit 1
fi

mkdir -p build/check "$(dirname "$output")"
log_file="build/check/capture-$(basename "$output" .png).log"
status=0
"$godot_bin" --path "$repo_dir" --resolution 1280x720 --quit-after 600 "$scene" \
	-- --capture="$repo_dir/$output" "$@" 2>&1 | tee "$log_file" || status=$?
if ((status != 0)) || grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|SHADER ERROR:|ERROR:|FAIL:)' "$log_file"; then
	echo "FAIL: capture failed with exit $status; see $log_file" >&2
	exit 1
fi
if ! grep -q "^CAPTURED: " "$log_file"; then
	echo "FAIL: capture marker is missing; see $log_file" >&2
	exit 1
fi
