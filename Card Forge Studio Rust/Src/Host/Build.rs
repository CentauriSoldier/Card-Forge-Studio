#![allow(non_snake_case)]
//! Compile independent copies of LuaEx's native helpers against the exact Lua
//! header version used by mlua. Only mlua links the Lua VM into the executable.
fn main() {
    let oLua = lua_src::Build::new().build(lua_src::Lua54);
    cc::Build::new()
        .cpp(true)
        .std("c++17")
        .include(oLua.include_dir())
        .file("LuaExNative/Filesystem.cpp")
        .compile("cfs_luaex_io");
    cc::Build::new()
        .include(oLua.include_dir())
        .file("LuaExNative/Runtime.c")
        .compile("cfs_lxc_native");
    println!("cargo:rerun-if-changed=LuaExNative");
}
