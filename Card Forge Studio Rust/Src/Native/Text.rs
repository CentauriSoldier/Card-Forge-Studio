#![allow(non_snake_case)]
//! Font masks are separate from materials: changing a rasterizer must not silently
//! change the equations used by built-in or Lua-defined effects.
use crate::{Rgba, RgbaImage, TextEffects::Mask};
use fontdue::layout::{CoordinateSystem, Layout, LayoutSettings, TextStyle};
use fontdue::{Font, FontSettings};

pub struct Typeface {
    font: Font,
}
impl Typeface {
    pub fn fromBytes(aBytes: Vec<u8>) -> Result<Self, String> {
        Self::fromFace(aBytes, 0)
    }
    pub fn fromFace(aBytes: Vec<u8>, nIndex: u32) -> Result<Self, String> {
        Ok(Self {
            font: Font::from_bytes(
                aBytes,
                FontSettings {
                    collection_index: nIndex,
                    ..FontSettings::default()
                },
            )
            .map_err(str::to_owned)?,
        })
    }
    pub fn measure(&self, sText: &str, nPixels: f32) -> Result<(f32, f32), String> {
        if !nPixels.is_finite() || nPixels <= 0.0 || nPixels > 4096.0 {
            return Err("Invalid font size".into());
        }
        let mut oLayout = Layout::new(CoordinateSystem::PositiveYDown);
        oLayout.reset(&LayoutSettings::default());
        oLayout.append(&[&self.font], &TextStyle::new(sText, nPixels, 0));
        let nWidth = oLayout
            .glyphs()
            .iter()
            .map(|oGlyph| {
                oGlyph.x
                    + self
                        .font
                        .metrics_indexed(oGlyph.key.glyph_index, nPixels)
                        .advance_width
            })
            .fold(0.0f32, f32::max);
        let nHeight = self
            .font
            .horizontal_line_metrics(nPixels)
            .map(|oMetrics| oMetrics.ascent - oMetrics.descent)
            .unwrap_or(nPixels);
        Ok((nWidth, nHeight))
    }
    pub fn mask(
        &self,
        sText: &str,
        nPixels: f32,
        nScale: u32,
        nPadding: u32,
    ) -> Result<Mask, String> {
        if !nPixels.is_finite()
            || nPixels <= 0.0
            || nPixels > 4096.0
            || nScale == 0
            || nScale > 4
            || nPadding > 64
        {
            return Err("Invalid text raster dimensions".into());
        }
        let mut oLayout = Layout::new(CoordinateSystem::PositiveYDown);
        oLayout.reset(&LayoutSettings::default());
        oLayout.append(
            &[&self.font],
            &TextStyle::new(sText, nPixels * nScale as f32, 0),
        );
        let aGlyphs = oLayout.glyphs();
        let nLeft = aGlyphs
            .iter()
            .map(|oGlyph| oGlyph.x.floor() as i64)
            .min()
            .unwrap_or(0);
        let nTop = aGlyphs
            .iter()
            .map(|oGlyph| oGlyph.y.floor() as i64)
            .min()
            .unwrap_or(0);
        let nRight = aGlyphs
            .iter()
            .map(|oGlyph| (oGlyph.x + oGlyph.width as f32).ceil() as i64)
            .max()
            .unwrap_or(1);
        let nBottom = aGlyphs
            .iter()
            .map(|oGlyph| (oGlyph.y + oGlyph.height as f32).ceil() as i64)
            .max()
            .unwrap_or(1);
        let nGuard = i64::from(nPadding * nScale);
        let nWidth = ((nRight - nLeft + 2 * nGuard).max(1) as usize).div_ceil(nScale as usize)
            * nScale as usize;
        let nHeight = ((nBottom - nTop + 2 * nGuard).max(1) as usize).div_ceil(nScale as usize)
            * nScale as usize;
        if nWidth
            .checked_mul(nHeight)
            .is_none_or(|nCount| nCount > 2_000_000)
        {
            return Err("Text exceeds raster limit".into());
        }
        let mut aMask = vec![0u8; nWidth * nHeight];
        for oGlyph in aGlyphs {
            let (_, aCoverage) = self.font.rasterize_config(oGlyph.key);
            let nX = oGlyph.x.floor() as i64 - nLeft + nGuard;
            let nY = oGlyph.y.floor() as i64 - nTop + nGuard;
            for y in 0..oGlyph.height {
                for x in 0..oGlyph.width {
                    let nIndex = (nY as usize + y) * nWidth + nX as usize + x;
                    let nAlpha = u32::from(aCoverage[y * oGlyph.width + x]);
                    let nOld = u32::from(aMask[nIndex]);
                    aMask[nIndex] = (nAlpha + (nOld * (255 - nAlpha) + 127) / 255).min(255) as u8;
                }
            }
        }
        let nFontHeight = self
            .font
            .horizontal_line_metrics(nPixels)
            .map(|oMetrics| oMetrics.ascent - oMetrics.descent)
            .unwrap_or(nPixels);
        Mask::new(nWidth, nHeight, aMask, nScale as f64, nFontHeight as f64)
    }
    pub fn render(
        &self,
        sText: &str,
        nPixels: f32,
        sEffect: &str,
        aColor: [u8; 4],
    ) -> Result<RgbaImage, String> {
        let bStamped = matches!(sEffect, "Stamped" | "StampedSilver");
        if !bStamped && !sEffect.is_empty() {
            return Err(format!("Unknown built-in effect: {sEffect}"));
        }
        let nScale = if bStamped { 3 } else { 1 };
        let oMask = self.mask(sText, nPixels, nScale, if bStamped { 8 } else { 0 })?;
        let mut oImage = if bStamped {
            oMask.shade(sEffect == "StampedSilver")
        } else {
            RgbaImage::from_fn(oMask.width as u32, oMask.height as u32, |x, y| {
                let nAlpha = (u32::from(oMask.alpha[y as usize * oMask.width + x as usize])
                    * u32::from(aColor[3])
                    + 127)
                    / 255;
                Rgba([aColor[0], aColor[1], aColor[2], nAlpha as u8])
            })
        };
        if nScale > 1 {
            oImage = image::imageops::resize(
                &oImage,
                oImage.width() / nScale,
                oImage.height() / nScale,
                image::imageops::FilterType::CatmullRom,
            );
        }
        Ok(oImage)
    }
}
