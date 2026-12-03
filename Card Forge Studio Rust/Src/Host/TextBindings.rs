#![allow(non_snake_case)]
//! Existing Forge text-effect calls enter Rust once for a complete text run.
use cfs_native::{Canvas, Fonts::Fonts};
use mlua::{Error, Lua, Result, Table};
use std::{cell::RefCell, path::Path, rc::Rc};

fn fontSettings(tStyle: &Table) -> Result<(String, f32, bool, bool)> {
    let sFamily = tStyle
        .get::<Option<String>>("Family")?
        .filter(|s| !s.is_empty())
        .unwrap_or("Times New Roman".into());
    let nPoints = tStyle
        .get::<Option<String>>("Size")?
        .and_then(|s| s.parse::<f32>().ok())
        .unwrap_or(12.0);
    let bBold = tStyle
        .get::<Option<String>>("Bold")?
        .is_some_and(|s| s.eq_ignore_ascii_case("true"));
    let bItalic = tStyle
        .get::<Option<String>>("Italic")?
        .is_some_and(|s| s.eq_ignore_ascii_case("true"));
    // Card-space uses 96 pixels per inch; style sizes are typographic points.
    Ok((sFamily, nPoints * 96.0 / 72.0, bBold, bItalic))
}

pub fn register(oLua: &Lua, pApplication: &Path, oCanvas: Rc<RefCell<Canvas>>) -> Result<()> {
    // Delay system-font enumeration until the first text request.
    let oFonts = Rc::new(RefCell::new(None::<Fonts>));
    let pFonts = pApplication.join("Fonts");
    let oMeasureFonts = oFonts.clone();
    let pMeasureFonts = pFonts.clone();
    let tNative: Table = oLua.globals().get("Native")?;
    tNative.set(
        "MeasureText",
        oLua.create_function(move |_, (tStyle, sText): (Table, String)| {
            let (sFamily, nSize, bBold, bItalic) = fontSettings(&tStyle)?;
            let mut oLibrary = oMeasureFonts.borrow_mut();
            oLibrary
                .get_or_insert_with(|| Fonts::new(&pMeasureFonts))
                .face(&sFamily, bBold, bItalic)
                .map_err(Error::external)?
                .measure(&sText, nSize)
                .map_err(Error::external)
        })?,
    )?;
    let tForge: Table = oLua.globals().get("Forge")?;
    tForge.set(
        "DrawTextEffect",
        oLua.create_function(
            move |oLua,
                  (sStyle, nX, nY, sText, sEffect, bCenterX, bCenterY): (
                String,
                f64,
                f64,
                String,
                String,
                Option<bool>,
                Option<bool>,
            )| {
                if !nX.is_finite()
                    || !nY.is_finite()
                    || sText.len() > 4096
                    || sText.contains(['\0', '\r', '\n'])
                    || sEffect.is_empty()
                {
                    return Err(Error::external("Invalid single-line text effect arguments"));
                }
                if sText.trim().is_empty() {
                    return Ok((nX, nY, 0u32, 0u32));
                }
                let tStyles: Table = oLua.globals().get("STYLE")?;
                let tStyle: Table = tStyles.get(sStyle)?;
                let (sFamily, nSize, bBold, bItalic) = fontSettings(&tStyle)?;
                let mut oLibrary = oFonts.borrow_mut();
                let oFace = oLibrary
                    .get_or_insert_with(|| Fonts::new(&pFonts))
                    .face(&sFamily, bBold, bItalic)
                    .map_err(Error::external)?;
                let tEffects: Table = oLua.globals().get("Effects")?;
                let oImage =
                    if let Some(tEffect) = tEffects.get::<Option<Table>>(sEffect.as_str())? {
                        let oMask = oFace
                            .mask(&sText, nSize, 1, tEffect.get("Padding")?)
                            .map_err(Error::external)?;
                        crate::customEffects::render(oLua, oMask, &tEffect)?
                    } else {
                        oFace
                            .render(&sText, nSize, &sEffect, [255; 4])
                            .map_err(Error::external)?
                    };
                let (nWidth, nHeight) = oImage.dimensions();
                let nLeft = if bCenterX == Some(true) {
                    nX - f64::from(nWidth) / 2.0
                } else {
                    nX
                };
                let nTop = if bCenterY == Some(true) {
                    nY - f64::from(nHeight) / 2.0
                } else {
                    nY
                };
                oCanvas
                    .borrow_mut()
                    .composite(&oImage, nLeft.round() as i64, nTop.round() as i64);
                Ok((nLeft, nTop, nWidth, nHeight))
            },
        )?,
    )?;
    Ok(())
}
