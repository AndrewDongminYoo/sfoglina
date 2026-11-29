#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_dir"
if [[ $# -gt 1 ]]; then
	echo "FAIL: usage is check.sh [suite|all]" >&2
	exit 1
fi
suite="${1:-sim}"

godot_bin="${GODOT_BIN:-godot}"
expected_version="$(tr -d '[:space:]' <.godot-version)"
actual_version="$("$godot_bin" --headless --version)"
if [[ $actual_version != "$expected_version" ]]; then
	echo "FAIL: Godot version must be $expected_version (found $actual_version)" >&2
	exit 1
fi

mkdir -p build/check
# Godot exits 0 after a script error, so the log is the real result.
run_engine() {
	local log_file="$1"
	shift
	local status=0
	"$godot_bin" --headless --path "$repo_dir" "$@" 2>&1 | tee "$log_file" || status=$?
	if ((status != 0)) || grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|FAIL:)' "$log_file"; then
		echo "FAIL: engine run failed with exit $status; see $log_file" >&2
		return 1
	fi
}

run_suite() {
	local name="$1"
	run_engine "build/check/$name.log" --quit-after 600 \
		--script tests/run_tests.gd -- --suite "$name" || return 1
	if ! grep -Eq "^PASS: $name checks=[1-9][0-9]* failures=0\$" "build/check/$name.log"; then
		echo "FAIL: $name completion marker is missing" >&2
		return 1
	fi
}

run_engine build/check/import.log --import

if [[ $suite != "all" ]]; then
	run_suite "$suite"
	exit 0
fi

# The suite list comes only from SUITES in tests/run_tests.gd.
run_engine build/check/list.log --quit-after 600 --script tests/run_tests.gd -- --list
suites=()
registered_scripts=()
while read -r marker name script; do
	if [[ $marker == "SUITE:" ]]; then
		suites+=("$name")
		registered_scripts+=("$script")
	fi
done <build/check/list.log
if ((${#suites[@]} == 0)); then
	echo "FAIL: no suites are registered in tests/run_tests.gd" >&2
	exit 1
fi

failed=()
# A test file that no SUITES entry names would skip its checks without a failure.
for test_file in tests/test_*.gd; do
	[[ -e $test_file ]] || continue
	registered=0
	for script in "${registered_scripts[@]}"; do
		if [[ $script == "res://$test_file" ]]; then
			registered=1
		fi
	done
	if ((registered == 0)); then
		echo "FAIL: $test_file is not registered in SUITES in tests/run_tests.gd" >&2
		failed+=("$test_file")
	fi
done

for name in "${suites[@]}"; do
	run_suite "$name" || failed+=("$name")
done

if ((${#failed[@]} > 0)); then
	echo "FAIL: all failed: ${failed[*]}" >&2
	exit 1
fi
echo "PASS: all suites=${#suites[@]} (${suites[*]})"
