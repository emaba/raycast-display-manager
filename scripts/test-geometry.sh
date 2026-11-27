#!/bin/sh
set -eu
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/display-manager-tests.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT HUP INT TERM
swiftc swift/Sources/DisplayManager/Geometry.swift tests/main.swift -o "$build_dir/tests"
"$build_dir/tests"
