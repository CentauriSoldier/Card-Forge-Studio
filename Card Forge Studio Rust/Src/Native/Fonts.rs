#![allow(non_snake_case)]
//! Named-font discovery is separate from glyph rasterization and material shading.
//! The host loads application fonts plus platform font directories once per library.
use crate::Text::Typeface;
use fontdb::{Database, Family, ID, Query, Style, Weight};
use std::{collections::HashMap, path::Path};

pub struct Fonts {
    database: Database,
    faces: HashMap<ID, Typeface>,
}
impl Fonts {
    pub fn new(pFonts: &Path) -> Self {
        let mut database = Database::new();
        database.load_system_fonts();
        database.load_fonts_dir(pFonts);
        Self {
            database,
            faces: HashMap::new(),
        }
    }
    pub fn face(&mut self, sFamily: &str, bBold: bool, bItalic: bool) -> Result<&Typeface, String> {
        let aFamilies = [Family::Name(sFamily)];
        let oQuery = Query {
            families: &aFamilies,
            weight: if bBold { Weight::BOLD } else { Weight::NORMAL },
            style: if bItalic {
                Style::Italic
            } else {
                Style::Normal
            },
            ..Query::default()
        };
        let nID = self
            .database
            .query(&oQuery)
            .ok_or_else(|| format!("Font family is unavailable: {sFamily}"))?;
        if !self.faces.contains_key(&nID) {
            let oFace = self
                .database
                .with_face_data(nID, |aData, nIndex| {
                    Typeface::fromFace(aData.to_vec(), nIndex)
                })
                .ok_or_else(|| format!("Could not read font family: {sFamily}"))??;
            self.faces.insert(nID, oFace);
        }
        Ok(&self.faces[&nID])
    }
}
