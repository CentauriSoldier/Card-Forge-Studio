#![allow(non_snake_case)]
//! Bind the existing LuaEx helpers to the host VM. Loading their old DLLs would
//! introduce another Lua implementation, so only these two known entry points
//! are supplied by the host; shared plugin files stay untouched.
use mlua::{Function, Lua, Result, Table};
use std::path::Path;

unsafe extern "C-unwind" {
    fn luaopen_luaex_io(pState: *mut mlua::ffi::lua_State) -> std::ffi::c_int;
    fn luaopen_lxc_hybrid(pState: *mut mlua::ffi::lua_State) -> std::ffi::c_int;
}

pub fn initialize(oLua: &Lua, pApplication: &Path) -> Result<()> {
    let tPackage: Table = oLua.globals().get("package")?;
    // SAFETY: Both entry points are compiled against the same Lua 5.4 headers
    // and linked to mlua's VM. They obey Lua's C stack/result-count contract.
    let fIO = unsafe { oLua.create_c_function(luaopen_luaex_io)? };
    let fLXC = unsafe { oLua.create_c_function(luaopen_lxc_hybrid)? };
    tPackage.set(
        "loadlib",
        oLua.create_function(move |_, (_pLibrary, sEntry): (String, String)| {
            let fOpen: Option<Function> = match sEntry.as_str() {
                "luaopen_luaex_io" => Some(fIO.clone()),
                "luaopen_lxc_hybrid" => Some(fLXC.clone()),
                _ => None,
            };
            Ok((
                fOpen,
                "External native modules are not enabled in the Rust host",
            ))
        })?,
    )?;
    let pPlugins = pApplication
        .join("Scripts/Plugins")
        .to_string_lossy()
        .replace('\\', "/");
    tPackage.set("path", format!("{pPlugins}/?.lua;{pPlugins}/?/init.lua"))?;
    oLua.load("require('LuaEx.init')").exec()?;
    Ok(())
}
