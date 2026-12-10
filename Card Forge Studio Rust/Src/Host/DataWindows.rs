#![allow(non_snake_case)]
//! Native data windows render snapshots. Lua session callbacks execute on the host
//! thread, never inside a background viewport or while its state lock is held.
use eframe::egui;
use mlua::{Result, Table};
use std::sync::{Arc, Mutex};

#[derive(Default)]
struct State {
    headers: Vec<String>,
    base: Vec<Vec<String>>,
    finalRows: Vec<Vec<String>>,
    visible: Vec<usize>,
    selected: Option<usize>,
    events: Vec<usize>,
    baseOpen: bool,
    finalOpen: bool,
}
#[derive(Clone, Default)]
pub struct DataWindows {
    state: Arc<Mutex<State>>,
}
impl DataWindows {
    pub fn load(&self, view: &Table) -> Result<()> {
        let headers: Vec<String> = view
            .get::<Table>("headers")?
            .sequence_values()
            .collect::<Result<_>>()?;
        let read = |name: &str| -> Result<Vec<Vec<String>>> {
            view.get::<Table>(name)?
                .sequence_values::<Table>()
                .map(|row| {
                    let row = row?;
                    headers
                        .iter()
                        .map(|header| row.get::<String>(header.as_str()))
                        .collect()
                })
                .collect()
        };
        let base = read("base")?;
        let finalRows = read("final")?;
        let visible = view
            .get::<Table>("visible")?
            .sequence_values::<usize>()
            .collect::<Result<Vec<_>>>()?;
        let mut state = self.state.lock().unwrap();
        state.headers = headers;
        state.base = base;
        state.finalRows = finalRows;
        state.visible = visible;
        state.selected = None;
        state.events.clear();
        Ok(())
    }
    pub fn open(&self, finalRows: bool) {
        let mut state = self.state.lock().unwrap();
        if finalRows {
            state.finalOpen = true;
        } else {
            state.baseOpen = true;
        }
    }
    pub fn takeSelections(&self) -> Vec<usize> {
        std::mem::take(&mut self.state.lock().unwrap().events)
    }
    pub fn show(&self, context: &egui::Context) {
        for (title, finalRows) in [("Base Data", false), ("Final Data", true)] {
            let open = {
                let state = self.state.lock().unwrap();
                if finalRows {
                    state.finalOpen
                } else {
                    state.baseOpen
                }
            };
            if !open {
                continue;
            }
            let state = self.state.clone();
            context.show_viewport_deferred(
                egui::ViewportId::from_hash_of(title),
                egui::ViewportBuilder::default()
                    .with_title(title)
                    .with_inner_size([1100.0, 650.0]),
                move |ctx, class| {
                    let mut state = state.lock().unwrap();
                    if ctx.input(|i| i.viewport().close_requested()) {
                        if finalRows {
                            state.finalOpen = false;
                        } else {
                            state.baseOpen = false;
                        }
                        ctx.send_viewport_cmd_to(
                            egui::ViewportId::ROOT,
                            egui::ViewportCommand::CancelClose,
                        );
                        return;
                    }
                    let mut selection = None;
                    let mut content = |ui: &mut egui::Ui| {
                        ui.label(
                            "Selection is connected; editing and saving are still being ported.",
                        );
                        egui::ScrollArea::both().id_salt(title).show_rows(
                            ui,
                            24.0,
                            state.visible.len() + 1,
                            |ui, range| {
                                let rows = if finalRows {
                                    &state.finalRows
                                } else {
                                    &state.base
                                };
                                for index in range {
                                    ui.horizontal(|ui| {
                                        if index == 0 {
                                            ui.add_sized([48.0, 24.0], egui::Label::new("ID"));
                                            for header in &state.headers {
                                                ui.add_sized(
                                                    [150.0, 24.0],
                                                    egui::Label::new(header).truncate(),
                                                );
                                            }
                                        } else {
                                            let source = state.visible[index - 1];
                                            if let Some(row) = rows.get(source - 1) {
                                                if ui
                                                    .add_sized(
                                                        [48.0, 24.0],
                                                        egui::Button::selectable(
                                                            state.selected == Some(source),
                                                            source.to_string(),
                                                        ),
                                                    )
                                                    .clicked()
                                                {
                                                    selection = Some(source);
                                                }
                                                for value in row {
                                                    if ui
                                                        .add_sized(
                                                            [150.0, 24.0],
                                                            egui::Button::selectable(
                                                                state.selected == Some(source),
                                                                value,
                                                            ),
                                                        )
                                                        .clicked()
                                                    {
                                                        selection = Some(source);
                                                    }
                                                }
                                            }
                                        }
                                    });
                                }
                            },
                        );
                    };
                    if class == egui::ViewportClass::Embedded {
                        egui::Window::new(title).show(ctx, &mut content);
                    } else {
                        egui::CentralPanel::default().show(ctx, &mut content);
                    }
                    if let Some(row) = selection {
                        state.selected = Some(row);
                        state.events.push(row);
                        ctx.request_repaint_of(egui::ViewportId::ROOT);
                    }
                },
            );
        }
    }
}
