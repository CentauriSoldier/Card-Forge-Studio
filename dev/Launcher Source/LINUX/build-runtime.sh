#!/usr/bin/env bash
# Usage: bash build-runtime.sh <private local build directory>
set -euo pipefail
build=$(realpath -- "${1:?Specify the local staging directory}")
sources=/home/cfs/Wx-Builder
lua_src="$sources/lua-5.4.9/src"
runtime="$build/stage/Bin/LINUX"
jobs=${CMAKE_BUILD_PARALLEL_LEVEL:-2}
mkdir -p "$runtime"

# The upstream Lua makefile writes beside the sources. Compile the library
# directly from those sources, leaving all intermediates on the build host.
lua_sources=()
for source in "$lua_src"/*.c; do
    case "${source##*/}" in
        lua.c|luac.c) continue ;;
    esac
    lua_sources+=("$source")
done
cc -std=gnu99 -O2 -fPIC -shared -DLUA_USE_LINUX -DLUA_COMPAT_5_3 \
    -Wl,-soname,liblua54.so -o "$runtime/liblua54.so" "${lua_sources[@]}" -lm -ldl
cc -std=gnu99 -O2 -DLUA_USE_LINUX -DLUA_COMPAT_5_3 "$lua_src/lua.c" \
    -L"$runtime" -llua54 '-Wl,-rpath,$ORIGIN' -o "$runtime/lua"

cmake_flags=(-DCMAKE_BUILD_TYPE=Release -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF
    '-DCMAKE_INSTALL_RPATH=$ORIGIN' -DCMAKE_POLICY_VERSION_MINIMUM=3.5)
cmake -S "$sources/wxWidgets-3.2.11" -B "$build/widgets" "${cmake_flags[@]}" \
    -DwxBUILD_TOOLKIT=gtk3 -DwxBUILD_SHARED=ON -DwxUSE_WEBVIEW=ON \
    -DwxUSE_WEBVIEW_WEBKIT=ON -DwxUSE_MEDIACTRL=ON -DwxUSE_GLCANVAS=ON

# Fail at configure time if a required library was silently switched off.
setup=("$build"/widgets/lib/wx/include/*/wx/setup.h)
for feature in WEBVIEW WEBVIEW_WEBKIT2 MEDIACTRL GLCANVAS STC XRC RICHTEXT PROPGRID HTML AUI RIBBON XML SOCKETS; do
    if ! grep -Eq "^#define wxUSE_${feature}[[:space:]]+1[[:space:]]*$" "${setup[0]}"; then
        echo "Required wxWidgets feature unavailable: $feature" >&2
        exit 1
    fi
done
cmake --build "$build/widgets" --parallel "$jobs"

components='webview;gl;stc;xrc;richtext;propgrid;html;media;aui;adv;core;xml;net;base'
cmake -S "$sources/wxlua-master/wxLua" -B "$build/wxlua" "${cmake_flags[@]}" \
    -DwxLua_LUA_LIBRARY_USE_BUILTIN=OFF -DwxLua_LUA_LIBRARY_VERSION=5.4 \
    -DwxLua_LUA_INCLUDE_DIR="$lua_src" -DwxLua_LUA_LIBRARY="$runtime/liblua54.so" \
    -DwxWidgets_CONFIG_EXECUTABLE="$build/widgets/wx-config" \
    -DwxWidgets_CONFIG_OPTIONS=--no-rpath -DwxWidgets_COMPONENTS="$components" -DwxLuaBind_COMPONENTS="$components"
for component in ${components//;/ }; do
    grep -Fqx "WXLUA_BINDTO_${component}:INTERNAL=TRUE" "$build/wxlua/CMakeCache.txt" || {
        echo "Required wxLua binding unavailable: $component" >&2
        exit 1
    }
done
cmake --build "$build/wxlua" --target wxLuaModule --parallel "$jobs"

module=$(find "$build/wxlua" -type f -name libwx.so -print -quit)
install -m 755 "$module" "$runtime/wx.so"
# Package by ELF SONAME so the SMB installation doesn't require Unix symlinks.
for library in "$build"/widgets/lib/libwx_*.so; do
    soname=$(readelf -d "$library" | sed -n 's/.*(SONAME).*\[\(.*\)\]/\1/p')
    install -m 755 "$library" "$runtime/${soname:?Missing wxWidgets SONAME}"
done
extension=webkit2_extu-3.2.so
extension_path=$(find "$build/widgets" -type f -name "$extension" -print -quit)
install -D -m 755 "$extension_path" "$runtime/lib/wx/3.2/web-extensions/$extension"
