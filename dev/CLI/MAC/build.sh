#!/usr/bin/env bash
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
build=$(mktemp -d "${TMPDIR:-/tmp}/cfs-cli.XXXXXXXX")
trap 'rm -rf -- "$build"' EXIT
cmake -S "$src" -B "$build" -DCMAKE_BUILD_TYPE=Release -DWX_BUILDER="${1:?Pass the WX Builder source directory}" "${@:2}"
cmake --build "$build"
cmake --install "$build"
