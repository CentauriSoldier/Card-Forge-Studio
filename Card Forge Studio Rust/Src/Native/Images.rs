#![allow(non_snake_case)]
//! Image variants preserve source pixels and alpha; source files are never mutated.
use crate::{Rgba, RgbaImage};

#[derive(Clone, Copy, Debug)]
pub struct Selection {
    pub hue: f64,
    pub range: f64,
    pub feather: f64,
    pub saturation: f64,
}
impl Selection {
    pub fn validate(&self) -> Result<(), String> {
        for (nValue, nMaximum) in [
            (self.hue, 360.0),
            (self.range, 180.0),
            (self.feather, 180.0),
            (self.saturation, 1.0),
        ] {
            if !nValue.is_finite() || !(0.0..=nMaximum).contains(&nValue) {
                return Err("Invalid selective tint".into());
            }
        }
        Ok(())
    }
    fn weight(&self, r: f64, g: f64, b: f64) -> f64 {
        let nMax = r.max(g).max(b);
        let nDelta = nMax - r.min(g).min(b);
        if nMax == 0.0 || nDelta == 0.0 {
            return 0.0;
        }
        let nSaturation = nDelta / nMax;
        if nSaturation <= self.saturation {
            return 0.0;
        }
        let nHue = if nMax == r {
            60.0 * ((g - b) / nDelta).rem_euclid(6.0)
        } else if nMax == g {
            60.0 * ((b - r) / nDelta + 2.0)
        } else {
            60.0 * ((r - g) / nDelta + 4.0)
        };
        let nDistance = ((nHue - self.hue + 180.0).rem_euclid(360.0) - 180.0).abs();
        let mut nHueWeight = 1.0;
        if nDistance > self.range {
            if self.feather == 0.0 {
                return 0.0;
            }
            nHueWeight = (1.0 - (nDistance - self.range) / self.feather).max(0.0);
        }
        nHueWeight = nHueWeight * nHueWeight * (3.0 - 2.0 * nHueWeight);
        let mut nWeight = ((nSaturation - self.saturation) / 0.15).min(1.0);
        nWeight = nWeight * nWeight * (3.0 - 2.0 * nWeight);
        nHueWeight * nWeight
    }
}

pub fn tint(
    oImage: &RgbaImage,
    aTint: [u8; 4],
    oSelection: Option<Selection>,
) -> Result<RgbaImage, String> {
    if let Some(oSelection) = oSelection {
        oSelection.validate()?;
    }
    let nPeak = f64::from(aTint[0].max(aTint[1]).max(aTint[2]));
    Ok(RgbaImage::from_fn(
        oImage.width(),
        oImage.height(),
        |x, y| {
            let aSource = oImage.get_pixel(x, y).0;
            let mut aResult = aSource;
            if let Some(oSelection) = oSelection {
                let nWeight = oSelection.weight(
                    f64::from(aSource[0]),
                    f64::from(aSource[1]),
                    f64::from(aSource[2]),
                );
                if nWeight > 0.0 {
                    let nValue = f64::from(aSource[0].max(aSource[1]).max(aSource[2]));
                    let nFactor = if nPeak > 0.0 { nValue / nPeak } else { 0.0 };
                    for i in 0..3 {
                        let nSource = f64::from(aSource[i]);
                        aResult[i] =
                            (nSource + (f64::from(aTint[i]) * nFactor - nSource) * nWeight + 0.5)
                                .floor()
                                .clamp(0.0, 255.0) as u8;
                    }
                    aResult[3] = (f64::from(aSource[3])
                        * (1.0 + (f64::from(aTint[3]) / 255.0 - 1.0) * nWeight)
                        + 0.5)
                        .floor()
                        .clamp(0.0, 255.0) as u8;
                }
            } else {
                for i in 0..4 {
                    aResult[i] = (u32::from(aSource[i]) * u32::from(aTint[i]) / 255) as u8;
                }
            }
            Rgba(aResult)
        },
    ))
}

pub fn crop(oImage: &RgbaImage, nRatio: f64, bOval: bool) -> Result<RgbaImage, String> {
    if !nRatio.is_finite() || nRatio <= 0.0 {
        return Err("Invalid image aspect ratio".into());
    }
    let nWidth = (f64::from(oImage.height()) * nRatio + 0.5)
        .floor()
        .clamp(1.0, f64::from(oImage.width())) as u32;
    let nHeight = (f64::from(oImage.width()) / nRatio + 0.5)
        .floor()
        .clamp(1.0, f64::from(oImage.height())) as u32;
    let mut oCrop = image::imageops::crop_imm(
        oImage,
        (oImage.width() - nWidth) / 2,
        (oImage.height() - nHeight) / 2,
        nWidth,
        nHeight,
    )
    .to_image();
    if bOval {
        let nRadiusX = f64::from(nWidth) / 2.0;
        let nRadiusY = f64::from(nHeight) / 2.0;
        for (x, y, oPixel) in oCrop.enumerate_pixels_mut() {
            let dx = (f64::from(x) + 0.5 - nRadiusX) / nRadiusX;
            let dy = (f64::from(y) + 0.5 - nRadiusY) / nRadiusY;
            let nCoverage =
                ((1.0 - (dx * dx + dy * dy).sqrt()) * nRadiusX.min(nRadiusY) + 0.5).clamp(0.0, 1.0);
            oPixel.0[3] = (f64::from(oPixel.0[3]) * nCoverage + 0.5).floor() as u8;
        }
    }
    Ok(oCrop)
}
