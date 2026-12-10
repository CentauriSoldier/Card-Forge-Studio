#![allow(non_snake_case)]
//! Native image resources and derived variants share one lifetime per game runtime.
use cfs_native::{
    Canvas,
    Images::{self, Selection},
    RgbaImage,
};
use mlua::{Error, Lua, Result, Table, Value};
use std::{
    cell::RefCell,
    collections::HashMap,
    path::{Path, PathBuf},
    rc::Rc,
    time::SystemTime,
};

struct Source {
    stamp: (u64, Option<SystemTime>),
    image: Rc<RgbaImage>,
    variants: HashMap<String, Rc<RgbaImage>>,
}
struct Library {
    root: PathBuf,
    missing: PathBuf,
    sources: HashMap<PathBuf, Source>,
}
#[derive(Clone, Copy)]
enum Mode {
    Plain(f64),
    Crop(bool),
    Circle,
    Tint([u8; 4], Option<Selection>),
}
impl Library {
    fn draw(
        &mut self,
        canvas: &mut Canvas,
        sPath: &str,
        x: f64,
        y: f64,
        w: Option<f64>,
        h: Option<f64>,
        mode: Mode,
    ) -> Result<()> {
        if !x.is_finite() || !y.is_finite() {
            return Err(Error::external("Invalid image position"));
        }
        // The Lua image API validates lexical VFS paths; canonical containment also
        // prevents a linked directory from escaping the selected game resource root.
        let root = self.root.canonicalize().map_err(Error::external)?;
        let requested = root.join(sPath);
        let file = match requested.canonicalize() {
            Ok(file) => {
                if !file.starts_with(&root) {
                    return Err(Error::external("Image leaves the resource root"));
                }
                file
            }
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => self.missing.clone(),
            Err(error) => return Err(Error::external(error)),
        };
        let metadata = std::fs::metadata(&file).map_err(Error::external)?;
        let stamp = (metadata.len(), metadata.modified().ok());
        if self
            .sources
            .get(&file)
            .is_none_or(|source| source.stamp != stamp)
        {
            let image = Rc::new(cfs_native::loadImage(&file).map_err(Error::external)?);
            self.sources.insert(
                file.clone(),
                Source {
                    stamp,
                    image,
                    variants: HashMap::new(),
                },
            );
        }
        let source = self.sources.get_mut(&file).unwrap();
        let width = w.unwrap_or(f64::from(source.image.width()));
        let height = h.unwrap_or(f64::from(source.image.height()));
        if !width.is_finite()
            || !height.is_finite()
            || width <= 0.0
            || height <= 0.0
            || width * height > 64_000_000.0
            || width > 64_000_000.0
            || height > 64_000_000.0
        {
            return Err(Error::external("Invalid image size"));
        }
        let (width, height) = if matches!(mode, Mode::Circle) {
            let d = w.unwrap_or(f64::from(source.image.width().min(source.image.height())));
            (d, d)
        } else {
            (width, height)
        };
        let (key, angle, center) = match mode {
            Mode::Plain(angle) => (format!("plain:{width}:{height}"), angle, false),
            Mode::Crop(oval) => (format!("crop:{oval}:{width}:{height}"), 0.0, true),
            Mode::Circle => (format!("circle:{width}"), 0.0, true),
            Mode::Tint(color, selection) => (
                format!("tint:{color:?}:{selection:?}:{width}:{height}"),
                0.0,
                false,
            ),
        };
        if !source.variants.contains_key(&key) {
            let variant = match mode {
                Mode::Plain(_) => source.image.as_ref().clone(),
                Mode::Crop(oval) => {
                    Images::crop(&source.image, width / height, oval).map_err(Error::external)?
                }
                Mode::Circle => Images::crop(&source.image, 1.0, true).map_err(Error::external)?,
                Mode::Tint(color, selection) => {
                    Images::tint(&source.image, color, selection).map_err(Error::external)?
                }
            };
            let variant = cfs_native::resize(
                &variant,
                width.round().max(1.0) as u32,
                height.round().max(1.0) as u32,
            );
            if source.variants.len() >= 64 {
                source.variants.clear();
            }
            source.variants.insert(key.clone(), Rc::new(variant));
        }
        let x = if center { x - width / 2.0 } else { x };
        let y = if center { y - height / 2.0 } else { y };
        canvas
            .compositeAt(&source.variants[&key], x, y, angle)
            .map_err(Error::external)
    }
}
fn imagePath(oLua: &Lua, sPath: String) -> Result<String> {
    // Reuse the application's original image-path contract, retained in Lua.
    oLua.load("return require('Application.ImagePath')")
        .eval::<mlua::Function>()?
        .call(sPath)
}
fn selection(vSelection: Value) -> Result<Option<Selection>> {
    let tInput = match vSelection {
        Value::Nil | Value::Boolean(false) => return Ok(None),
        Value::Boolean(true) => None,
        Value::Table(t) => Some(t),
        _ => return Err(Error::external("Invalid selective tint")),
    };
    let value = |name: &str, default: f64| -> Result<f64> {
        Ok(match &tInput {
            Some(t) => t.get::<Option<f64>>(name)?.unwrap_or(default),
            None => default,
        })
    };
    let result = Selection {
        hue: value("Hue", 40.0)?,
        range: value("Range", 20.0)?,
        feather: value("Feather", 10.0)?,
        saturation: value("Saturation", 0.2)?,
    };
    result.validate().map_err(Error::external)?;
    Ok(Some(result))
}
pub fn register(
    lua: &Lua,
    application: &Path,
    root: &Path,
    canvas: Rc<RefCell<Canvas>>,
) -> Result<()> {
    let library = Rc::new(RefCell::new(Library {
        root: root.to_path_buf(),
        missing: application.join("Images/Missing.png"),
        sources: HashMap::new(),
    }));
    let forge: Table = lua.globals().get("Forge")?;
    let (cache, target) = (library.clone(), canvas.clone());
    forge.set(
        "DrawImage",
        lua.create_function(
            move |lua,
                  (path, x, y, w, h, angle): (
                String,
                f64,
                f64,
                Option<f64>,
                Option<f64>,
                Option<f64>,
            )| {
                cache.borrow_mut().draw(
                    &mut target.borrow_mut(),
                    &imagePath(lua, path)?,
                    x,
                    y,
                    w,
                    h,
                    Mode::Plain(angle.unwrap_or(0.0)),
                )
            },
        )?,
    )?;
    for (name, oval) in [("DrawImageCropped", false), ("DrawImageOval", true)] {
        let (cache, target) = (library.clone(), canvas.clone());
        forge.set(
            name,
            lua.create_function(
                move |lua, (path, x, y, w, h): (String, f64, f64, f64, f64)| {
                    cache.borrow_mut().draw(
                        &mut target.borrow_mut(),
                        &imagePath(lua, path)?,
                        x,
                        y,
                        Some(w),
                        Some(h),
                        Mode::Crop(oval),
                    )
                },
            )?,
        )?;
    }
    let (cache, target) = (library.clone(), canvas.clone());
    forge.set(
        "DrawImageCircular",
        lua.create_function(
            move |lua, (path, x, y, d): (String, f64, f64, Option<f64>)| {
                cache.borrow_mut().draw(
                    &mut target.borrow_mut(),
                    &imagePath(lua, path)?,
                    x,
                    y,
                    d,
                    d,
                    Mode::Circle,
                )
            },
        )?,
    )?;
    forge.set(
        "DrawImageTinted",
        lua.create_function(
            move |lua,
                  (path, x, y, w, h, color, select): (
                String,
                f64,
                f64,
                Option<f64>,
                Option<f64>,
                Table,
                Value,
            )| {
                let color = [
                    color.get(1)?,
                    color.get(2)?,
                    color.get(3)?,
                    color.get::<Option<u8>>(4)?.unwrap_or(255),
                ];
                library.borrow_mut().draw(
                    &mut canvas.borrow_mut(),
                    &imagePath(lua, path)?,
                    x,
                    y,
                    w,
                    h,
                    Mode::Tint(color, selection(select)?),
                )
            },
        )?,
    )?;
    Ok(())
}
