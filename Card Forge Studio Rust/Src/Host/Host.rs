#![allow(non_snake_case)]
#[path = "CustomEffects.rs"]
mod customEffects;
#[path = "DataWindows.rs"]
mod dataWindows;
#[path = "Framework.rs"]
mod framework;
#[path = "ImageBindings.rs"]
mod imageBindings;
#[path = "Runtime.rs"]
mod runtime;
#[path = "TextBindings.rs"]
mod textBindings;
use eframe::egui;
use mlua::Table;
use runtime::Runtime;
use std::path::PathBuf;

#[derive(Clone)]
struct Action {
    name: String,
    action: String,
}
struct Menu {
    name: String,
    items: Vec<Action>,
}
struct Layout {
    title: String,
    width: f32,
    height: f32,
    menus: Vec<Menu>,
    controls: Vec<Action>,
}
impl Layout {
    fn load(pRoot: &std::path::Path) -> Result<Self, Box<dyn std::error::Error>> {
        let oLua = mlua::Lua::new();
        let pLayout = pRoot.join("Scripts/Layout/Main.lua");
        let tLayout: Table = oLua
            .load(std::fs::read_to_string(&pLayout)?)
            .set_name(pLayout.to_string_lossy())
            .eval()?;
        let readActions = |tItems: Table| -> mlua::Result<Vec<Action>> {
            tItems
                .sequence_values::<Table>()
                .map(|tItem| {
                    let tItem = tItem?;
                    Ok(Action {
                        name: tItem.get("Name")?,
                        action: tItem.get("Action")?,
                    })
                })
                .collect()
        };
        let mut menus = Vec::new();
        for tMenu in tLayout.get::<Table>("Menus")?.sequence_values::<Table>() {
            let tMenu = tMenu?;
            menus.push(Menu {
                name: tMenu.get("Name")?,
                items: readActions(tMenu.get("Items")?)?,
            });
        }
        Ok(Self {
            title: tLayout.get("Title")?,
            width: tLayout.get("Width")?,
            height: tLayout.get("Height")?,
            menus,
            controls: readActions(tLayout.get("Controls")?)?,
        })
    }
}
struct Studio {
    layout: Layout,
    runtime: Runtime,
    applicationRoot: PathBuf,
    gameRoot: Option<PathBuf>,
    cardSets: Vec<(String, String)>,
    cardSet: Option<Table>,
    dataWindows: dataWindows::DataWindows,
    script: Option<PathBuf>,
    source: String,
    showSource: bool,
    showStatus: bool,
    status: String,
    texture: Option<egui::TextureHandle>,
}
impl Studio {
    fn new(layout: Layout, pRoot: PathBuf) -> mlua::Result<Self> {
        Ok(Self {
            layout,
            runtime: Runtime::new(&pRoot, pRoot.clone())?,
            applicationRoot: pRoot,
            gameRoot: None,
            cardSets: Vec::new(),
            cardSet: None,
            dataWindows: dataWindows::DataWindows::default(),
            script: None,
            source: String::new(),
            showSource: false,
            showStatus: false,
            status: "No card loaded".into(),
            texture: None,
        })
    }
    fn render(&mut self, oContext: &egui::Context) {
        let Some(pScript) = self.script.as_ref() else {
            return;
        };
        let nStart = std::time::Instant::now();
        match self.runtime.execute(pScript) {
            Ok(()) => {
                let oCanvas = self.runtime.canvas.borrow();
                let oImage = egui::ColorImage::from_rgba_unmultiplied(
                    [
                        oCanvas.image.width() as usize,
                        oCanvas.image.height() as usize,
                    ],
                    oCanvas.image.as_raw(),
                );
                self.texture = Some(oContext.load_texture(
                    "Card preview",
                    oImage,
                    egui::TextureOptions::LINEAR,
                ));
                self.status = format!(
                    "Rendered in {:.1} ms",
                    nStart.elapsed().as_secs_f64() * 1000.0
                );
            }
            Err(oError) => self.status = oError.to_string(),
        }
    }
    fn loadSet(&mut self, path: &str) -> mlua::Result<()> {
        let root = self
            .gameRoot
            .as_ref()
            .ok_or_else(|| mlua::Error::external("Open a game first"))?;
        let runtime = Runtime::new(&self.applicationRoot, root.clone())?;
        let set = runtime.loadCardSet(&self.applicationRoot, path)?;
        self.dataWindows.load(&set.get::<Table>("View")?)?;
        self.status = format!("Loaded {}", set.get::<String>("Name")?);
        self.source = std::fs::read_to_string(root.join(path).join("Draw.lua"))
            .map_err(mlua::Error::external)?;
        self.runtime = runtime;
        self.cardSet = Some(set);
        self.script = None;
        self.texture = None;
        self.dataWindows.open(false);
        self.dataWindows.open(true);
        Ok(())
    }
    fn action(&mut self, sAction: &str, oContext: &egui::Context) {
        match sAction {
            "openGame" => {
                if let Some(pGame) = rfd::FileDialog::new()
                    .set_title("Open game resource folder")
                    .pick_folder()
                {
                    let result = (|| -> mlua::Result<()> {
                        let runtime = Runtime::new(&self.applicationRoot, pGame.clone())?;
                        let sets = runtime.cardSets()?;
                        self.runtime = runtime;
                        self.gameRoot = Some(pGame);
                        self.cardSets = sets;
                        self.cardSet = None;
                        self.script = None;
                        self.texture = None;
                        self.status = format!("Game opened: {} card sets", self.cardSets.len());
                        Ok(())
                    })();
                    if let Err(error) = result {
                        self.status = error.to_string();
                    }
                }
            }
            "baseData" => self.dataWindows.open(false),
            "finalData" => self.dataWindows.open(true),
            "exit" => oContext.send_viewport_cmd(egui::ViewportCommand::Close),
            "open" => {
                if let Some(pFile) = rfd::FileDialog::new()
                    .add_filter("Lua draw script", &["lua"])
                    .pick_file()
                {
                    match Runtime::new(
                        &self.applicationRoot,
                        pFile.parent().unwrap_or(&self.runtime.root).to_path_buf(),
                    ) {
                        Ok(oRuntime) => {
                            self.source = std::fs::read_to_string(&pFile).unwrap_or_default();
                            self.runtime = oRuntime;
                            self.script = Some(pFile);
                            self.render(oContext);
                        }
                        Err(oError) => self.status = oError.to_string(),
                    }
                }
            }
            "reload" => self.render(oContext),
            "export" => {
                if self.texture.is_some() {
                    if let Some(pFile) = rfd::FileDialog::new()
                        .add_filter("PNG", &["png"])
                        .save_file()
                    {
                        self.status = match self.runtime.canvas.borrow().save(&pFile) {
                            Ok(()) => "Preview exported".into(),
                            Err(sError) => sError,
                        };
                    }
                }
            }
            "source" => self.showSource = true,
            "status" => self.showStatus = true,
            // Face switching is enabled only when a loaded card set supplies both callbacks.
            _ => {}
        }
    }
}
impl eframe::App for Studio {
    fn update(&mut self, oContext: &egui::Context, _oFrame: &mut eframe::Frame) {
        let mut sAction = None;
        let mut sCardSet = None;
        egui::TopBottomPanel::top("menus").show(oContext, |ui| {
            egui::MenuBar::new().ui(ui, |ui| {
                for oMenu in &self.layout.menus {
                    ui.menu_button(&oMenu.name, |ui| {
                        if oMenu.name == "Card Set" {
                            for (path, title) in &self.cardSets {
                                if ui.button(title).clicked() {
                                    sCardSet = Some(path.clone());
                                    ui.close();
                                }
                            }
                        }
                        if oMenu.items.is_empty() {
                            ui.label("Migration pending");
                        }
                        for oItem in &oMenu.items {
                            if ui.button(&oItem.name).clicked() {
                                sAction = Some(oItem.action.clone());
                                ui.close();
                            }
                        }
                    });
                }
            });
            ui.horizontal(|ui| {
                for oControl in &self.layout.controls {
                    let bEnabled = oControl.action == "reload" && self.script.is_some();
                    if ui
                        .add_enabled(bEnabled, egui::Button::new(&oControl.name))
                        .clicked()
                    {
                        sAction = Some(oControl.action.clone());
                    }
                }
            });
        });
        egui::TopBottomPanel::bottom("status").show(oContext, |ui| {
            ui.label(&self.status);
        });
        egui::CentralPanel::default().show(oContext, |ui| {
            if let Some(oTexture) = &self.texture {
                let nSize = oTexture.size_vec2();
                let nScale = (ui.available_width() / nSize.x)
                    .min(ui.available_height() / nSize.y)
                    .max(0.01);
                ui.centered_and_justified(|ui| {
                    ui.image((oTexture.id(), nSize * nScale));
                });
            } else {
                ui.centered_and_justified(|ui| {
                    ui.heading("Card Forge Studio");
                });
            }
        });
        egui::Window::new("Source")
            .open(&mut self.showSource)
            .show(oContext, |ui| {
                // This view is read-only until the original editor save/undo contracts are ported.
                ui.add(
                    egui::TextEdit::multiline(&mut self.source)
                        .code_editor()
                        .interactive(false)
                        .desired_rows(30),
                );
            });
        egui::Window::new("Migration status").open(&mut self.showStatus).show(oContext,|ui| {
            ui.label("Rust window host and rendering bridge are under construction.");
            ui.label("Existing card-set loading, editing, export systems and full API compatibility are not yet ported.");
        });
        self.dataWindows.show(oContext);
        for row in self.dataWindows.takeSelections() {
            if let Some(set) = &self.cardSet {
                let result = (|| -> mlua::Result<()> {
                    set.get::<Table>("View")?
                        .get::<mlua::Function>("select")?
                        .call::<()>((row, 1))?;
                    self.status =
                        format!("Selected source row {row}; full draw integration is pending");
                    Ok(())
                })();
                if let Err(error) = result {
                    self.status = error.to_string();
                }
            }
        }
        if let Some(path) = sCardSet {
            if let Err(error) = self.loadSet(&path) {
                self.status = error.to_string();
            }
        }
        if let Some(sAction) = sAction {
            self.action(&sAction, oContext);
        }
    }
}
fn main() -> Result<(), Box<dyn std::error::Error>> {
    let aArgs: Vec<String> = std::env::args().collect();
    let pRoot = std::env::var_os("CFS_RUST_ROOT")
        .map(PathBuf::from)
        .unwrap_or_else(|| std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../.."));
    let oLayout = Layout::load(&pRoot)?;
    if aArgs.get(1).is_some_and(|sArg| sArg == "--check-set") {
        let pGame =
            PathBuf::from(aArgs.get(2).ok_or("Expected game resource root")?).canonicalize()?;
        let sSet = aArgs.get(3).ok_or("Expected game-relative card-set path")?;
        let oRuntime = Runtime::new(&pRoot, pGame)?;
        let tSet = oRuntime.loadCardSet(&pRoot, sSet)?;
        let tData: Table = tSet.get("Data")?;
        let tRows: Table = tData.get("base")?;
        let tFinal: Table = tData.get("final")?;
        assert_eq!(tRows.raw_len(), tFinal.raw_len());
        println!(
            "Loaded {}: {} processed rows; {} messages",
            tSet.get::<String>("Name")?,
            tRows.raw_len(),
            oRuntime.logs.borrow().len()
        );
        for sMessage in oRuntime.logs.borrow().iter() {
            eprintln!("{sMessage}");
        }
        return Ok(());
    }
    if aArgs.get(1).is_some_and(|sArg| sArg == "--check-framework") {
        // LuaEx requires debug metatable access; game Lua is not a security sandbox.
        let oLua = unsafe { mlua::Lua::unsafe_new() };
        framework::initialize(&oLua, &pRoot)?;
        oLua.load("assert(LUAEX_INIT); assert(type(io.scanfiles) == 'function'); assert(('ok'):isempty() == false)").exec()?;
        println!("LuaEx initialization and native filesystem integration passed");
        return Ok(());
    }
    if aArgs.get(1).is_some_and(|sArg| sArg == "--check") {
        let oRuntime = Runtime::new(&pRoot, pRoot.clone())?;
        oRuntime.lua.load("Forge.SetCanvasSize(32,32); Forge.Clear(Color.RGBA(0,0,0,0)); Forge.DrawRectangle(2,3,4,5,Color.RGBA(255,0,0,255));").exec()?;
        assert_eq!(
            oRuntime.canvas.borrow().image.get_pixel(2, 3).0,
            [255, 0, 0, 255]
        );
        println!("Rust host, Lua layout and native drawing bridge passed");
        return Ok(());
    }
    if aArgs.get(1).is_some_and(|sArg| sArg == "--render") {
        let pScript =
            PathBuf::from(aArgs.get(2).ok_or("Expected draw script path")?).canonicalize()?;
        let pOutput = PathBuf::from(aArgs.get(3).ok_or("Expected output PNG path")?);
        let oRuntime = Runtime::new(
            &pRoot,
            pScript
                .parent()
                .ok_or("Missing script folder")?
                .to_path_buf(),
        )?;
        oRuntime.execute(&pScript)?;
        oRuntime.canvas.borrow().save(&pOutput)?;
        return Ok(());
    }
    let sTitle = oLayout.title.clone();
    let oOptions = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default().with_inner_size([oLayout.width, oLayout.height]),
        ..Default::default()
    };
    let oStudio = Studio::new(oLayout, pRoot)?;
    eframe::run_native(&sTitle, oOptions, Box::new(move |_| Ok(Box::new(oStudio))))?;
    Ok(())
}
