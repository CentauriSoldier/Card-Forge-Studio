#!/usr/bin/env bash
# Usage: bash build-runtime.sh <private build directory> <WX Builder source directory>
# Builds both Mac architectures from the existing sources; never edits those sources.
set -euo pipefail
build=$(cd -- "${1:?Specify the build directory}" && pwd -P)
sources=$(cd -- "${2:?Specify WX Builder sources}" && pwd -P)
lua_src="$sources/lua-5.4.9/src"
runtime="$build/stage/Bin/MAC"
jobs=${CMAKE_BUILD_PARALLEL_LEVEL:-3}
export MACOSX_DEPLOYMENT_TARGET=12.0
mkdir -p "$runtime"

lua_sources=()
for source in "$lua_src"/*.c; do
    case "${source##*/}" in
        lua.c|luac.c) continue ;;
    esac
    lua_sources+=("$source")
done
xcrun clang -std=gnu99 -O2 -arch arm64 -arch x86_64 -dynamiclib \
    -DLUA_USE_MACOSX -DLUA_COMPAT_5_3 \
    -Wl,-install_name,@rpath/liblua54.dylib -Wl,-headerpad_max_install_names \
    -o "$runtime/liblua54.dylib" "${lua_sources[@]}"
xcrun clang -std=gnu99 -O2 -arch arm64 -arch x86_64 \
    -DLUA_USE_MACOSX -DLUA_COMPAT_5_3 "$lua_src/lua.c" \
    -L"$runtime" -llua54 -Wl,-rpath,@loader_path -o "$runtime/lua"

cmake_flags=(-DCMAKE_BUILD_TYPE=Release '-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64'
    -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
    -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF '-DCMAKE_INSTALL_RPATH=@loader_path'
    '-DCMAKE_INSTALL_NAME_DIR=@rpath' -DCMAKE_POLICY_VERSION_MINIMUM=3.5)
cmake -S "$sources/wxWidgets-3.2.11" -B "$build/widgets" "${cmake_flags[@]}" \
    -DwxBUILD_TOOLKIT=osx_cocoa -DwxBUILD_SHARED=ON -DwxBUILD_TESTS=OFF \
    -DwxBUILD_SAMPLES=OFF -DwxUSE_WEBVIEW=ON -DwxUSE_WEBVIEW_WEBKIT=ON \
    -DwxUSE_MEDIACTRL=ON -DwxUSE_GLCANVAS=ON \
    -DwxUSE_LIBJPEG=builtin -DwxUSE_LIBPNG=builtin -DwxUSE_LIBTIFF=builtin \
    -DwxUSE_REGEX=builtin -DwxUSE_ZLIB=builtin -DwxUSE_EXPAT=builtin

setup=("$build"/widgets/lib/wx/include/*/wx/setup.h)
for feature in WEBVIEW WEBVIEW_WEBKIT MEDIACTRL GLCANVAS STC XRC RICHTEXT PROPGRID HTML AUI RIBBON XML SOCKETS; do
    if ! grep -Eq "^#define wxUSE_${feature}[[:space:]]+1[[:space:]]*$" "${setup[0]}"; then
        echo "Required wxWidgets feature unavailable: $feature" >&2
        exit 1
    fi
done
cmake --build "$build/widgets" --parallel "$jobs"

components='webview;gl;stc;xrc;richtext;propgrid;html;media;aui;adv;core;xml;net;base'
cmake -S "$sources/wxlua-master/wxLua" -B "$build/wxlua" "${cmake_flags[@]}" \
    -DwxLua_LUA_LIBRARY_USE_BUILTIN=OFF -DwxLua_LUA_LIBRARY_VERSION=5.4 \
    -DwxLua_LUA_INCLUDE_DIR="$lua_src" -DwxLua_LUA_LIBRARY="$runtime/liblua54.dylib" \
    -DwxWidgets_CONFIG_EXECUTABLE="$build/widgets/wx-config" \
    -DwxWidgets_CONFIG_OPTIONS=--no-rpath -DwxWidgets_COMPONENTS="$components" -DwxLuaBind_COMPONENTS="$components"
for component in ${components//;/ }; do
    grep -Fqx "WXLUA_BINDTO_${component}:INTERNAL=TRUE" "$build/wxlua/CMakeCache.txt" || {
        echo "Required wxLua binding unavailable: $component" >&2
        exit 1
    }
done
cmake --build "$build/wxlua" --target wxLuaModule --parallel "$jobs"

module=$(find "$build/wxlua" -type f -name libwx.dylib -print -quit)
test -n "$module" || { echo 'wxLua module was not produced' >&2; exit 1; }
install -m 755 "$module" "$runtime/wx.so"
# Package by Mach-O install name so Windows does not need Unix symlinks.
while IFS= read -r -d '' library; do
    identity=$(xcrun otool -arch arm64 -D "$library" | tail -n 1)
    test -n "$identity" || { echo "Missing library identity: $library" >&2; exit 1; }
    install -m 755 "$library" "$runtime/${identity##*/}"
done < <(find "$build/widgets/lib" -type f -name 'libwx_*.dylib' -print0)

# Rewrite only packaged copies. Reject dependencies outside the bundle or macOS.
for binary in "$runtime"/*; do
    xcrun lipo -verify_arch arm64 x86_64 "$binary"
    case "$binary" in
        *.dylib|*.so) xcrun install_name_tool -id "@rpath/${binary##*/}" "$binary" ;;
    esac
    while IFS= read -r dependency; do
        case "$dependency" in
            /usr/lib/*|/System/Library/*) continue ;;
        esac
        name=${dependency##*/}
        test -f "$runtime/$name" || {
            echo "Unbundled dependency: $dependency ($binary)" >&2
            exit 1
        }
        xcrun install_name_tool -change "$dependency" "@loader_path/$name" "$binary"
    done < <(xcrun otool -arch arm64 -L "$binary" | tail -n +2 | sed -E 's/^[[:space:]]+//; s/ \(compatibility version.*$//')
done
