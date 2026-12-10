#![allow(non_snake_case)]
//! Built-in stamped materials, using the existing Lua equations and threefold sampling.
//! The mask is supplied separately so rasterizer parity can be tested independently.
use image::{Rgba, RgbaImage};
const BANDS: [(f64, f64); 7] = [
    (0.0, 235.0),
    (0.16, 228.0),
    (0.40, 208.0),
    (0.55, 174.0),
    (0.68, 196.0),
    (0.82, 200.0),
    (1.0, 159.0),
];

pub struct Mask {
    pub width: usize,
    pub height: usize,
    pub alpha: Vec<u8>,
    pub distance: Vec<f64>,
    pub scale: f64,
    pub fontHeight: f64,
}
impl Mask {
    pub fn new(
        nWidth: usize,
        nHeight: usize,
        aAlpha: Vec<u8>,
        nScale: f64,
        nFontHeight: f64,
    ) -> Result<Self, String> {
        let nCount = nWidth
            .checked_mul(nHeight)
            .ok_or("Mask dimensions overflow")?;
        if nWidth == 0
            || nHeight == 0
            || nCount > 2_000_000
            || aAlpha.len() != nCount
            || !nScale.is_finite()
            || nScale <= 0.0
            || !nFontHeight.is_finite()
            || nFontHeight <= 0.0
        {
            return Err("Invalid text mask".into());
        }
        let aDistance = aAlpha
            .iter()
            .map(|&nAlpha| if nAlpha >= 128 { f64::INFINITY } else { 0.0 })
            .collect();
        let mut oMask = Self {
            width: nWidth,
            height: nHeight,
            alpha: aAlpha,
            distance: aDistance,
            scale: nScale,
            fontHeight: nFontHeight,
        };
        for y in 0..nHeight {
            for x in 0..nWidth {
                let i = y * nWidth + x;
                if oMask.distance[i] != 0.0 {
                    let (x, y) = (x as isize, y as isize);
                    oMask.distance[i] = oMask.distance[i]
                        .min(oMask.rawDistance(x - 1, y) + 1.0)
                        .min(oMask.rawDistance(x, y - 1) + 1.0)
                        .min(oMask.rawDistance(x - 1, y - 1) + 1.414214)
                        .min(oMask.rawDistance(x + 1, y - 1) + 1.414214);
                }
            }
        }
        for y in (0..nHeight).rev() {
            for x in (0..nWidth).rev() {
                let i = y * nWidth + x;
                if oMask.distance[i] != 0.0 {
                    let (x, y) = (x as isize, y as isize);
                    oMask.distance[i] = oMask.distance[i]
                        .min(oMask.rawDistance(x + 1, y) + 1.0)
                        .min(oMask.rawDistance(x, y + 1) + 1.0)
                        .min(oMask.rawDistance(x + 1, y + 1) + 1.414214)
                        .min(oMask.rawDistance(x - 1, y + 1) + 1.414214);
                }
            }
        }
        Ok(oMask)
    }
    fn rawDistance(&self, x: isize, y: isize) -> f64 {
        if x < 0 || y < 0 || x >= self.width as isize || y >= self.height as isize {
            0.0
        } else {
            self.distance[y as usize * self.width + x as usize]
        }
    }
    pub fn distance(&self, x: f64, y: f64) -> f64 {
        self.rawDistance(
            (x * self.scale + 0.5).floor() as isize,
            (y * self.scale + 0.5).floor() as isize,
        ) / self.scale
    }
    pub fn alpha(&self, x: f64, y: f64) -> f64 {
        let (x, y) = (
            (x * self.scale + 0.5).floor() as isize,
            (y * self.scale + 0.5).floor() as isize,
        );
        if x < 0 || y < 0 || x >= self.width as isize || y >= self.height as isize {
            0.0
        } else {
            f64::from(self.alpha[y as usize * self.width + x as usize])
        }
    }
    pub fn shade(&self, bNeutral: bool) -> RgbaImage {
        let mut oResult = RgbaImage::new(self.width as u32, self.height as u32);
        let nWidth = self.width as f64 / self.scale;
        let nHeight = self.height as f64 / self.scale;
        let nBevel = (self.fontHeight * 0.045).clamp(1.25, 3.5);
        let nDepth = (self.fontHeight * 0.085).clamp(2.0, 4.0);
        let aColumns: Vec<_> = (0..self.width)
            .map(|x| {
                let x = x as f64 / self.scale;
                (
                    (x / nWidth.max(1.0) * std::f64::consts::PI * 3.0)
                        .sin()
                        .powf(8.0),
                    0.025 * (x / (nWidth - 1.0).max(1.0) - 0.5),
                )
            })
            .collect();
        for y in 0..self.height {
            let nY = y as f64 / self.scale;
            let nPositionRow = (nY - 8.0) / (nHeight - 17.0).max(1.0);
            let nBounceRow = (-((nY - nHeight + 10.0) / 4.0).powf(2.0)).exp();
            let nBrushRow = 0.9 * (nY * 17.3).sin();
            for (x, &(nLampColumn, nTilt)) in aColumns.iter().enumerate() {
                let nX = x as f64 / self.scale;
                let nAlpha = f64::from(self.alpha[y * self.width + x]);
                let nDistance = self.distance[y * self.width + x] / self.scale;
                let (mut nWallAlpha, mut nWallDepth, mut nShadow) = (0.0, 0.0, 0.0);
                let (mut nWallR, mut nWallG, mut nWallB) = (0.0, 0.0, 0.0);
                if nAlpha < 255.0 {
                    for nStep in 1..=8 {
                        let nOffset = nDepth * nStep as f64 / 8.0;
                        let nSample = self.alpha(nX - nOffset * 0.6, nY - nOffset);
                        if nSample > nWallAlpha {
                            nWallAlpha = nSample;
                            nWallDepth = nOffset;
                        }
                    }
                    nShadow = (self.alpha(nX - nDepth * 0.6 - 1.0, nY - nDepth - 1.0)
                        + self.alpha(nX - nDepth * 0.6 - 2.0, nY - nDepth - 2.0))
                        * 0.28;
                    let nWallLight = 42.0 + 19.0 * (1.0 - nWallDepth / nDepth);
                    if bNeutral {
                        nWallR = nWallLight;
                        nWallG = nWallLight;
                        nWallB = nWallLight;
                    } else {
                        let nBounce = nBounceRow * nLampColumn;
                        nWallR = nWallLight + 5.0 + 66.0 * nBounce;
                        nWallG = nWallLight + 2.0 + 30.0 * nBounce;
                        nWallB = nWallLight - 4.0;
                    }
                }
                let (mut nRed, mut nGreen, mut nBlue) = (nWallR, nWallG, nWallB);
                if nAlpha > 0.0 {
                    let nDX = (self.distance(nX + 1.0, nY - 1.0)
                        + 2.0 * self.distance(nX + 1.0, nY)
                        + self.distance(nX + 1.0, nY + 1.0)
                        - self.distance(nX - 1.0, nY - 1.0)
                        - 2.0 * self.distance(nX - 1.0, nY)
                        - self.distance(nX - 1.0, nY + 1.0))
                        / 8.0;
                    let nDY = (self.distance(nX - 1.0, nY + 1.0)
                        + 2.0 * self.distance(nX, nY + 1.0)
                        + self.distance(nX + 1.0, nY + 1.0)
                        - self.distance(nX - 1.0, nY - 1.0)
                        - 2.0 * self.distance(nX, nY - 1.0)
                        - self.distance(nX + 1.0, nY - 1.0))
                        / 8.0;
                    let nLight = (nDX + nDY) / (2.0 * (nDX * nDX + nDY * nDY + 0.25)).sqrt();
                    let nPosition = (nPositionRow + nTilt).clamp(0.0, 1.0);
                    let mut nFace = 159.0;
                    for aPair in BANDS.windows(2) {
                        let (tPrevious, tNext) = (aPair[0], aPair[1]);
                        if nPosition <= tNext.0 {
                            let nMix = (nPosition - tPrevious.0) / (tNext.0 - tPrevious.0);
                            let nMix = nMix * nMix * (3.0 - 2.0 * nMix);
                            nFace = tPrevious.1 + (tNext.1 - tPrevious.1) * nMix;
                            break;
                        }
                    }
                    let nBlend = ((nDistance - nBevel + 0.2) / 0.4).clamp(0.0, 1.0);
                    let nBlend = nBlend * nBlend * (3.0 - 2.0 * nBlend);
                    let nLip =
                        (-((nDistance - nBevel + 0.18) / 0.22).powf(2.0)).exp() * nLight.max(0.0);
                    let nEdge = (118.0 + 131.0 * nLight).max(48.0) + 25.0 * nLip;
                    let nBrush = nBrushRow + 0.45 * (nY * 31.7 + nX * 0.035).sin();
                    let nValue = nEdge + (nFace - nEdge) * nBlend + nBrush * nBlend;
                    if bNeutral {
                        nRed = nValue;
                        nGreen = nValue;
                        nBlue = nValue;
                    } else {
                        let nNormal = (nDX * nDX + nDY * nDY + 0.1).sqrt();
                        let nLowerEdge = (-nDY / nNormal).max(0.0) * (1.0 - nBlend);
                        let nLamp = 0.35 + 0.65 * nLampColumn;
                        let nWarmth =
                            nLowerEdge * (-((nPosition - 0.9) / 0.18).powf(2.0)).exp() * nLamp;
                        nRed = nValue + 8.0 + 70.0 * nWarmth;
                        nGreen = nValue + 5.0 + 25.0 * nWarmth;
                        nBlue = nValue - 35.0 * nWarmth;
                    }
                }
                let nFront = nAlpha / 255.0;
                let nBack = nWallAlpha / 255.0;
                let nOpacity = nFront + nBack * (1.0 - nFront);
                if nOpacity > 0.0 {
                    nRed = (nRed * nFront + nWallR * nBack * (1.0 - nFront)) / nOpacity;
                    nGreen = (nGreen * nFront + nWallG * nBack * (1.0 - nFront)) / nOpacity;
                    nBlue = (nBlue * nFront + nWallB * nBack * (1.0 - nFront)) / nOpacity;
                }
                let nShadowOpacity = nShadow / 255.0 * (1.0 - nOpacity);
                let nTotal = nOpacity + nShadowOpacity;
                if nTotal > 0.0 {
                    nRed = (nRed * nOpacity + 5.0 * nShadowOpacity) / nTotal;
                    nGreen = (nGreen * nOpacity + 5.0 * nShadowOpacity) / nTotal;
                    nBlue = (nBlue * nOpacity + 5.0 * nShadowOpacity) / nTotal;
                }
                let byte = |nValue: f64| (nValue + 0.5).floor().clamp(0.0, 255.0) as u8;
                oResult.put_pixel(
                    x as u32,
                    y as u32,
                    Rgba([byte(nRed), byte(nGreen), byte(nBlue), byte(nTotal * 255.0)]),
                );
            }
        }
        oResult
    }
}
