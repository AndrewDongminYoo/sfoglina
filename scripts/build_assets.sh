#!/usr/bin/env bash
set -euo pipefail

# Rebuilds the generated 3D assets from their Blender scripts.
# The .glb files are committed so that CI only imports them; change the script
# in tools/blender/, run this, and commit both. Do not edit a .glb by hand.
#
# Usage: BLENDER_BIN=/Applications/Blender.app/Contents/MacOS/Blender bash scripts/build_assets.sh [pasta_machine|workshop_props|pasta_extruder]

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_dir"
target="${1:-pasta_machine}"
if [[ $# -gt 1 || ($target != pasta_machine && $target != workshop_props && $target != pasta_extruder) ]]; then
	echo "FAIL: usage is build_assets.sh [pasta_machine|workshop_props|pasta_extruder]" >&2
	exit 1
fi

blender_bin="${BLENDER_BIN:-blender}"
expected_version="$(tr -d '[:space:]' <.blender-version)"
actual_version="$("$blender_bin" --version 2>/dev/null | sed -n '1s/^Blender //p' | tr -d '[:space:]')"
if [[ $actual_version != "$expected_version" ]]; then
	echo "FAIL: Blender version must be $expected_version (found ${actual_version:-none})" >&2
	exit 1
fi

mkdir -p assets build/assets
if [[ $target == pasta_machine ]]; then
	destination="$repo_dir/assets/pasta_machine.glb"
	outputs=(pasta_machine.glb)
elif [[ $target == pasta_extruder ]]; then
	destination="$repo_dir/assets/pasta_extruder.glb"
	outputs=(pasta_extruder.glb)
else
	destination="$repo_dir/assets"
	outputs=(workbench.glb pasta_knife.glb)
fi
log_file="build/assets/$target.log"
status=0
"$blender_bin" --background --factory-startup \
	--python "tools/blender/$target.py" -- "$destination" \
	>"$log_file" 2>&1 || status=$?
# Blender can exit 0 after a Python error, so the log is the real result.
if ((status != 0)) || grep -Eq '^(Traceback|Error:|FAIL:)' "$log_file"; then
	tail -n 40 "$log_file" >&2
	echo "FAIL: asset build failed with exit $status; see $log_file" >&2
	exit 1
fi
for output in "${outputs[@]}"; do
	if [[ ! -s assets/$output ]] || ! grep -Fxq "PASS: exported $repo_dir/assets/$output" "$log_file"; then
		echo "FAIL: export did not produce assets/$output; see $log_file" >&2
		exit 1
	fi
	echo "PASS: assets/$output"
done
