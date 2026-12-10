#![allow(non_snake_case)]
//! Native rendering services. Lua owns application declarations, not pixel loops.
pub mod TextEffects;
pub use image::{Rgba, RgbaImage};
use std::path::Path;

pub struct Canvas {
    pub image: RgbaImage,
}
impl Canvas {
    pub fn new(nWidth: u32, nHeight: u32) -> Result<Self, String> {
        if nWidth == 0 || nHeight == 0 || u64::from(nWidth) * u64::from(nHeight) > 64_000_000 {
            return Err("Invalid canvas dimensions".into());
        }
        Ok(Self {
            image: RgbaImage::new(nWidth, nHeight),
        })
    }
    pub fn clear(&mut self, aColor: [u8; 4]) {
        for oPixel in self.image.pixels_mut() {
            *oPixel = Rgba(aColor);
        }
    }
    pub fn rectangle(&mut self, nX: i64, nY: i64, nWidth: u32, nHeight: u32, aColor: [u8; 4]) {
        let nRight = nX
            .saturating_add(i64::from(nWidth))
            .min(i64::from(self.image.width()));
        let nBottom = nY
            .saturating_add(i64::from(nHeight))
            .min(i64::from(self.image.height()));
        for y in nY.max(0)..nBottom {
            for x in nX.max(0)..nRight {
                image::Pixel::blend(self.image.get_pixel_mut(x as u32, y as u32), &Rgba(aColor));
            }
        }
    }
    pub fn composite(&mut self, oImage: &RgbaImage, nX: i64, nY: i64) {
        image::imageops::overlay(&mut self.image, oImage, nX, nY);
    }
    /// Place a pre-scaled image at a fractional position, rotating about its center.
    /// Bilinear samples use premultiplied color so transparent RGB cannot form halos.
    pub fn compositeAt(
        &mut self,
        oImage: &RgbaImage,
        nX: f64,
        nY: f64,
        nAngle: f64,
    ) -> Result<(), String> {
        if !nX.is_finite() || !nY.is_finite() || !nAngle.is_finite() {
            return Err("Nonfinite image transform".into());
        }
        if nAngle == 0.0 && nX.fract() == 0.0 && nY.fract() == 0.0 {
            self.composite(oImage, nX as i64, nY as i64);
            return Ok(());
        }
        let (s, c) = nAngle.to_radians().sin_cos();
        let hw = f64::from(oImage.width()) / 2.0;
        let hh = f64::from(oImage.height()) / 2.0;
        let cx = nX + hw;
        let cy = nY + hh;
        let ex = c.abs() * hw + s.abs() * hh;
        let ey = s.abs() * hw + c.abs() * hh;
        let left = (cx - ex - 1.0)
            .floor()
            .max(0.0)
            .min(f64::from(self.image.width())) as u32;
        let right = (cx + ex + 1.0)
            .ceil()
            .max(0.0)
            .min(f64::from(self.image.width())) as u32;
        let top = (cy - ey - 1.0)
            .floor()
            .max(0.0)
            .min(f64::from(self.image.height())) as u32;
        let bottom = (cy + ey + 1.0)
            .ceil()
            .max(0.0)
            .min(f64::from(self.image.height())) as u32;
        for y in top..bottom {
            for x in left..right {
                let dx = f64::from(x) + 0.5 - cx;
                let dy = f64::from(y) + 0.5 - cy;
                let sx = c * dx + s * dy + hw - 0.5;
                let sy = -s * dx + c * dy + hh - 0.5;
                let ix = sx.floor() as i64;
                let iy = sy.floor() as i64;
                let fx = sx - sx.floor();
                let fy = sy - sy.floor();
                let mut a = [0.0f64; 4];
                for (ox, oy, w) in [
                    (0, 0, (1.0 - fx) * (1.0 - fy)),
                    (1, 0, fx * (1.0 - fy)),
                    (0, 1, (1.0 - fx) * fy),
                    (1, 1, fx * fy),
                ] {
                    let px = ix + ox;
                    let py = iy + oy;
                    if px < 0
                        || py < 0
                        || px >= i64::from(oImage.width())
                        || py >= i64::from(oImage.height())
                    {
                        continue;
                    }
                    let p = oImage.get_pixel(px as u32, py as u32).0;
                    let alpha = f64::from(p[3]) * w;
                    a[3] += alpha;
                    for i in 0..3 {
                        a[i] += f64::from(p[i]) * alpha;
                    }
                }
                if a[3] > 0.0 {
                    let p = Rgba([
                        (a[0] / a[3] + 0.5).floor() as u8,
                        (a[1] / a[3] + 0.5).floor() as u8,
                        (a[2] / a[3] + 0.5).floor() as u8,
                        (a[3] + 0.5).floor().min(255.0) as u8,
                    ]);
                    image::Pixel::blend(self.image.get_pixel_mut(x, y), &p);
                }
            }
        }
        Ok(())
    }
    pub fn save(&self, pFile: &Path) -> Result<(), String> {
        self.image.save(pFile).map_err(|oError| oError.to_string())
    }
}
pub mod Fonts;
pub mod Images;
pub mod Text;

pub fn loadImage(pFile: &Path) -> Result<RgbaImage, String> {
    image::open(pFile)
        .map(|oImage| oImage.into_rgba8())
        .map_err(|oError| oError.to_string())
}
pub fn resize(oImage: &RgbaImage, nWidth: u32, nHeight: u32) -> RgbaImage {
    image::imageops::resize(
        oImage,
        nWidth,
        nHeight,
        image::imageops::FilterType::CatmullRom,
    )
}
