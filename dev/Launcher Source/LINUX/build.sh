#!/usr/bin/env bash
# Build on local disk, then install the verified launcher and runtime together.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
app=$(cd -- "$here/../../../Card Forge Studio" && pwd -P)
build=$(mktemp -d "${CFS_BUILD_PARENT:-/var/tmp}/cfs-linux.XXXXXXXX")
echo "Local build directory: $build"
bash "$here/build-runtime.sh" "$build"
stage="$build/stage"
runtime="$stage/Bin/LINUX"
cc -std=c11 -O2 -Wall -Wextra -Werror "$here/launcher.c" \
    -I/home/cfs/Wx-Builder/lua-5.4.9/src -L"$runtime" -llua54 \
    '-Wl,-rpath,$ORIGIN/Bin/LINUX' -o "$stage/Card Forge Studio"

# Resolve the packaged ELF dependencies without running Studio.
mapfile -d '' runtime_files < <(find "$runtime" -type f -print0)
for binary in "$stage/Card Forge Studio" "${runtime_files[@]}"; do
    dynamic=$(readelf -d "$binary")
    if [[ "$dynamic" == *"$build/"* ]]; then
        echo "Staging path embedded in dynamic section: $binary" >&2
        exit 1
    fi
    resolved=$(env -u LD_LIBRARY_PATH -u LD_PRELOAD ldd "$binary")
    if grep -Fq 'not found' <<< "$resolved"; then
        echo "$resolved" >&2
        exit 1
    fi
    if grep -E 'lib(lua54|wx_).* => ' <<< "$resolved" | grep -Fv "$runtime/"; then
        echo "A bundled library resolved outside the staged runtime: $binary" >&2
        exit 1
    fi
done
"$runtime/lua" -e 'assert(_VERSION == "Lua 5.4")'
if [[ ${1:-} == --stage-only ]]; then
    exit 0
fi
install -d "$app/Bin/LINUX"
for binary in "${runtime_files[@]}"; do
    destination="$app/Bin/LINUX/${binary#"$runtime/"}"
    install -D -m 755 "$binary" "$destination"
    cmp "$binary" "$destination"
done
install -m 755 "$stage/Card Forge Studio" "$app/Card Forge Studio"
cmp "$stage/Card Forge Studio" "$app/Card Forge Studio"
test -x "$app/Card Forge Studio" || { echo "Mount did not preserve executable permission" >&2; exit 1; }
