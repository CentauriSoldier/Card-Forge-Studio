#![allow(non_snake_case)]
//! Lua-facing renderer bindings. Each call crosses into Rust once per operation,
//! never once per pixel for built-in effects.
use cfs_native::{Canvas, Text::Typeface};
use mlua::{Error, Lua, Result, Table};
use std::{
    cell::RefCell,
    collections::HashMap,
    path::{Path, PathBuf},
    rc::Rc,
};

pub struct Runtime {
    pub lua: Lua,
    pub canvas: Rc<RefCell<Canvas>>,
    pub root: PathBuf,
    pub logs: Rc<RefCell<Vec<String>>>,
}
impl Runtime {
    pub fn new(pApplication: &Path, pRoot: PathBuf) -> Result<Self> {
        // LuaEx uses debug metatable access. User scripts retain Studio's trusted-code model.
        let lua = unsafe { Lua::unsafe_new() };
        crate::framework::initialize(&lua, pApplication)?;
        let canvas = Rc::new(RefCell::new(
            Canvas::new(825, 1125).map_err(Error::external)?,
        ));
        let oRuntime = Self {
            lua,
            canvas,
            root: pRoot,
            logs: Rc::new(RefCell::new(Vec::new())),
        };
        oRuntime.register()?;
        crate::imageBindings::register(
            &oRuntime.lua,
            pApplication,
            &oRuntime.root,
            oRuntime.canvas.clone(),
        )?;
        let tPackage: Table = oRuntime.lua.globals().get("package")?;
        let sOldPath: String = tPackage.get("path")?;
        let pScripts = pApplication
            .join("Scripts")
            .to_string_lossy()
            .replace(std::path::MAIN_SEPARATOR, "/");
        tPackage.set("path", format!("{pScripts}/?.lua;{sOldPath}"))?;
        crate::textBindings::register(&oRuntime.lua, pApplication, oRuntime.canvas.clone())?;
        Ok(oRuntime)
    }
    fn register(&self) -> Result<()> {
        let oLua = &self.lua;
        let tNative = oLua.create_table()?;
        tNative.set(
            "ResourceRoot",
            self.root
                .to_string_lossy()
                .replace(std::path::MAIN_SEPARATOR, "/"),
        )?;
        let pRoot = self.root.clone();
        tNative.set(
            "ReadResource",
            oLua.create_function(move |oLua, sPath: String| {
                let pFile = resolve(&pRoot, &sPath)?;
                oLua.create_string(std::fs::read(pFile).map_err(Error::external)?)
            })?,
        )?;
        let pRoot = self.root.clone();
        tNative.set(
            "ResourceExists",
            oLua.create_function(move |_, sPath: String| {
                let pRoot = pRoot.canonicalize().map_err(Error::external)?;
                let pFile = match pRoot.join(sPath).canonicalize() {
                    Ok(pFile) => pFile,
                    Err(oError) if oError.kind() == std::io::ErrorKind::NotFound => {
                        return Ok(false);
                    }
                    Err(oError) => return Err(Error::external(oError)),
                };
                if !pFile.starts_with(&pRoot) {
                    return Err(Error::external("Resource is outside the active root"));
                }
                Ok(pFile.is_file())
            })?,
        )?;
        let tLogs = self.logs.clone();
        tNative.set(
            "Log",
            oLua.create_function(move |_, sText: String| {
                tLogs.borrow_mut().push(sText);
                Ok(())
            })?,
        )?;
        let tLogs = self.logs.clone();
        tNative.set(
            "ClearLog",
            oLua.create_function(move |_, ()| {
                tLogs.borrow_mut().clear();
                Ok(())
            })?,
        )?;
        oLua.globals().set("Native", tNative)?;
        let tForge = oLua.create_table()?;
        let oCanvas = self.canvas.clone();
        tForge.set(
            "Clear",
            oLua.create_function(move |_, tColor: Table| {
                oCanvas.borrow_mut().clear(color(&tColor)?);
                Ok(())
            })?,
        )?;
        let oCanvas = self.canvas.clone();
        tForge.set(
            "SetCanvasSize",
            oLua.create_function(move |_, (nWidth, nHeight): (u32, u32)| {
                *oCanvas.borrow_mut() = Canvas::new(nWidth, nHeight).map_err(Error::external)?;
                Ok(())
            })?,
        )?;
        let oCanvas = self.canvas.clone();
        tForge.set(
            "DrawRectangle",
            oLua.create_function(
                move |_, (nX, nY, nWidth, nHeight, tColor): (f64, f64, u32, u32, Table)| {
                    if !nX.is_finite() || !nY.is_finite() {
                        return Err(Error::external("Nonfinite rectangle position"));
                    }
                    oCanvas.borrow_mut().rectangle(
                        nX.round() as i64,
                        nY.round() as i64,
                        nWidth,
                        nHeight,
                        color(&tColor)?,
                    );
                    Ok(())
                },
            )?,
        )?;
        let oCanvas = self.canvas.clone();
        let pRoot = self.root.clone();
        let tFonts = Rc::new(RefCell::new(HashMap::<PathBuf, Typeface>::new()));
        tForge.set(
            "RenderText",
            oLua.create_function(move |oLua, tArgs: Table| {
                let pFont = resolve(&pRoot, &tArgs.get::<String>("Font")?)?;
                let mut tFonts = tFonts.borrow_mut();
                if !tFonts.contains_key(&pFont) {
                    tFonts.insert(
                        pFont.clone(),
                        Typeface::fromBytes(std::fs::read(&pFont).map_err(Error::external)?)
                            .map_err(Error::external)?,
                    );
                }
                let sText = tArgs.get::<String>("Text")?;
                let nPixels = tArgs.get::<f32>("Size")?;
                let sEffect = tArgs.get::<Option<String>>("Effect")?.unwrap_or_default();
                let aColor = match tArgs.get::<Option<Table>>("Color")? {
                    Some(tColor) => color(&tColor)?,
                    None => [255; 4],
                };
                let tEffects: Table = oLua.globals().get("Effects")?;
                let oImage =
                    if let Some(tEffect) = tEffects.get::<Option<Table>>(sEffect.as_str())? {
                        let nPadding = tEffect.get::<u32>("Padding")?;
                        let oMask = tFonts[&pFont]
                            .mask(&sText, nPixels, 1, nPadding)
                            .map_err(Error::external)?;
                        crate::customEffects::render(oLua, oMask, &tEffect)?
                    } else {
                        tFonts[&pFont]
                            .render(&sText, nPixels, &sEffect, aColor)
                            .map_err(Error::external)?
                    };
                let (nWidth, nHeight) = (oImage.width(), oImage.height());
                let nX = tArgs.get::<i64>("X")?;
                let nY = tArgs.get::<i64>("Y")?;
                oCanvas.borrow_mut().composite(&oImage, nX, nY);
                Ok((nWidth, nHeight))
            })?,
        )?;
        oLua.globals().set("Effects", oLua.create_table()?)?;
        oLua.globals().set("Forge", tForge)?;
        let tColor = oLua.create_table()?;
        tColor.set(
            "RGBA",
            oLua.create_function(|oLua, (r, g, b, a): (u8, u8, u8, Option<u8>)| {
                oLua.create_sequence_from([r, g, b, a.unwrap_or(255)])
            })?,
        )?;
        tColor.set("RGB", tColor.get::<mlua::Function>("RGBA")?)?;
        oLua.globals().set("Color", tColor)?;
        Ok(())
    }
    pub fn cardSets(&self) -> Result<Vec<(String, String)>> {
        let pRoot = self.root.join("CardSets");
        let mut result = Vec::new();
        let fName:mlua::Function=self.lua.load("return function(path) local ini=Ini(Native.ReadResource(path..'/Info.ini')); return ini.GetValue('SETTINGS','Name'); end").eval()?;
        for entry in std::fs::read_dir(pRoot).map_err(Error::external)? {
            let entry = entry.map_err(Error::external)?;
            if !entry.path().is_dir() {
                continue;
            }
            let name = entry
                .file_name()
                .into_string()
                .map_err(|_| Error::external("Card-set directory name is not UTF-8"))?;
            let path = format!("CardSets/{name}");
            let title: String = fName.call(path.clone())?;
            result.push((path, title));
        }
        result.sort_by(|a, b| {
            a.1.to_lowercase()
                .cmp(&b.1.to_lowercase())
                .then(a.0.cmp(&b.0))
        });
        Ok(result)
    }
    pub fn loadCardSet(&self, pApplication: &Path, sCardSet: &str) -> Result<Table> {
        let tPackage: Table = self.lua.globals().get("package")?;
        let sOldPath: String = tPackage.get("path")?;
        let pScripts = pApplication
            .join("Scripts")
            .to_string_lossy()
            .replace(std::path::MAIN_SEPARATOR, "/");
        tPackage.set(
            "path",
            format!("{pScripts}/?.lua;{pScripts}/?/init.lua;{sOldPath}"),
        )?;
        let tSession: Table = self
            .lua
            .load("return require('Application.Bootstrap')")
            .eval()?;
        tSession.get::<mlua::Function>("Load")?.call(sCardSet)
    }
    pub fn execute(&self, pScript: &Path) -> Result<()> {
        let sCode = std::fs::read_to_string(pScript).map_err(Error::external)?;
        self.lua
            .load(&sCode)
            .set_name(pScript.to_string_lossy())
            .exec()
    }
}
fn color(tColor: &Table) -> Result<[u8; 4]> {
    Ok([
        tColor.get(1)?,
        tColor.get(2)?,
        tColor.get(3)?,
        tColor.get::<Option<u8>>(4)?.unwrap_or(255),
    ])
}
// Native paths are constrained to the explicitly selected resource root, including links.
// This does not sandbox arbitrary Lua execution; game scripts remain executable code.
fn resolve(pRoot: &Path, pFile: &str) -> Result<PathBuf> {
    let pRoot = pRoot.canonicalize().map_err(Error::external)?;
    let pFile = pRoot.join(pFile).canonicalize().map_err(Error::external)?;
    if !pFile.starts_with(&pRoot) {
        return Err(Error::external("Resource is outside the active root"));
    }
    Ok(pFile)
}
