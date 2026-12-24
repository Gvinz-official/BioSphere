#!/usr/bin/env bash
# Runs the headless test suite. Usage: GODOT=/path/to/godot tools/run_tests.sh [file name parts]
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . res://tests/test_runner.tscn -- "$@"
