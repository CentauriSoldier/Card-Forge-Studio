#!/usr/bin/env bash
# Usage: bash build.sh <WX Builder source directory> [--stage-only]
# The .app stays beside Scripts and Bin/MAC. It is not a standalone application.
# Compile/package checks only: this script never launches Studio or its Lua runtime.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
sources=$(cd -- "${1:?Specify WX Builder sources}" && pwd -P)
app="$here/../../../Card Forge Studio"
build=$(mktemp -d "${CFS_BUILD_PARENT:-${TMPDIR:-/tmp}}/cfs-mac.XXXXXXXX")
echo "Local build directory: $build"
bash "$here/build-runtime.sh" "$build" "$sources"
stage="$build/stage"
runtime="$stage/Bin/MAC"
bundle="$stage/Card Forge Studio.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
install -m 644 "$here/Info.plist" "$bundle/Contents/Info.plist"
plutil -lint "$bundle/Contents/Info.plist"
export MACOSX_DEPLOYMENT_TARGET=12.0
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -arch arm64 -arch x86_64 \
    "$here/launcher.c" -I"$sources/lua-5.4.9/src" -L"$runtime" -llua54 \
    -Wl,-rpath,@executable_path/../../../Bin/MAC \
    -o "$bundle/Contents/MacOS/Card Forge Studio"

# Verify each architecture without executing it. No build-host libraries may escape.
for binary in "$runtime"/* "$bundle/Contents/MacOS/Card Forge Studio"; do
    xcrun lipo -verify_arch arm64 x86_64 "$binary"
    for architecture in arm64 x86_64; do
        while IFS= read -r dependency; do
            case "$dependency" in
                /usr/lib/*|/System/Library/*) continue ;;
                @loader_path/*|@rpath/*)
                    test -f "$runtime/${dependency##*/}" && continue ;;
            esac
            echo "Unresolved packaged dependency: $dependency ($binary, $architecture)" >&2
            exit 1
        done < <(xcrun otool -arch "$architecture" -L "$binary" | tail -n +2 | sed -E 's/^[[:space:]]+//; s/ \(compatibility version.*$//')
        if xcrun otool -arch "$architecture" -l "$binary" | grep -F "$build/"; then
            echo "Build path retained in load commands: $binary" >&2
            exit 1
        fi
    done
    # Ad-hoc signatures satisfy Mach-O integrity requirements, not publisher trust.
    codesign --force --sign - "$binary"
    codesign --verify --strict "$binary"
done
printf '%s\n' 'Experimental Mac build: arm64 and x86_64; macOS 12 or later.' \
    'Compiled and packaged; NOT runtime-tested. Not notarized.' \
    'Keep this application bundle beside the shared Scripts and Bin directories.' \
    > "$bundle/Contents/Resources/Build.txt"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
archive="$build/Card-Forge-Studio-MAC.tar.gz"
tar -czf "$archive" -C "$stage" Bin 'Card Forge Studio.app'
shasum -a 256 "$archive"
if [[ -n ${GITHUB_OUTPUT:-} ]]; then
    printf 'archive=%s\n' "$archive" >> "$GITHUB_OUTPUT"
fi
if [[ ${2:-} == --stage-only ]]; then
    exit 0
fi
mkdir -p "$app/Bin/MAC"
cp -R "$runtime/." "$app/Bin/MAC/"
cp -R "$bundle" "$app/"
diff -r "$runtime" "$app/Bin/MAC"
diff -r "$bundle" "$app/Card Forge Studio.app"
