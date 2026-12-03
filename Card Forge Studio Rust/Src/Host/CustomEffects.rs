#![allow(non_snake_case)]
//! User effects stay in Lua and retain the Alpha/Distance sampling contract.
//! Built-in materials never enter this per-pixel callback path.
use cfs_native::{Rgba, RgbaImage, TextEffects::Mask};
use mlua::{Error, Function, Lua, Result, Table};
use std::rc::Rc;

pub fn render(oLua: &Lua, oMask: Mask, tEffect: &Table) -> Result<RgbaImage> {
    if tEffect
        .get::<Option<bool>>("NeedsSignedDistance")?
        .unwrap_or(false)
    {
        return Err(Error::external(
            "Signed-distance custom effects are not yet ported",
        ));
    }
    let oMask = Rc::new(oMask);
    let tMask = oLua.create_table()?;
    tMask.set("Width", oMask.width)?;
    tMask.set("Height", oMask.height)?;
    tMask.set("FontHeight", oMask.fontHeight)?;
    let oAlpha = oMask.clone();
    tMask.set(
        "Alpha",
        oLua.create_function(move |_, (nX, nY): (f64, f64)| {
            if !nX.is_finite() || !nY.is_finite() {
                return Err(Error::external("Nonfinite mask coordinate"));
            }
            Ok(oAlpha.alpha(nX, nY))
        })?,
    )?;
    let oDistance = oMask.clone();
    tMask.set(
        "Distance",
        oLua.create_function(move |_, (nX, nY): (f64, f64)| {
            if !nX.is_finite() || !nY.is_finite() {
                return Err(Error::external("Nonfinite mask coordinate"));
            }
            Ok(oDistance.distance(nX, nY))
        })?,
    )?;
    let fShade: Function = tEffect.get("Shade")?;
    let mut oImage = RgbaImage::new(oMask.width as u32, oMask.height as u32);
    for y in 0..oMask.height {
        for x in 0..oMask.width {
            let (r, g, b, a): (f64, f64, f64, f64) = fShade.call((tMask.clone(), x, y))?;
            let mut aBytes = [0u8; 4];
            for (nIndex, nValue) in [r, g, b, a].into_iter().enumerate() {
                if !nValue.is_finite() {
                    return Err(Error::external(
                        "Effect Shade must return four finite color components",
                    ));
                }
                aBytes[nIndex] = (nValue + 0.5).floor().clamp(0.0, 255.0) as u8;
            }
            oImage.put_pixel(x as u32, y as u32, Rgba(aBytes));
        }
    }
    Ok(oImage)
}
