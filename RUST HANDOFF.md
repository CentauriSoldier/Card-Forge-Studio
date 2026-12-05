# RUST HANDOFF — Card Forge Studio

Prepared December 3, 2026, from inspection of the current source.

## 1. Required reading and operating rules — start here

Before implementation:

1. Read the current user-provided standing rules and applicable project instructions. The current conversation contains rules through 20; the repository's AI RULES.md inspected during this review contains rules through 18. The file is not a complete replacement for the current user instructions.
2. Read ALL capitalized Markdown files throughout the Card-Forge-Studio repository, including subfolders. Do not limit this reading to the repository root or Card Forge Studio Rust. Include the original application, Engine, dev/archive and experimental subfolders.
3. Read the external LuaEx README:
   C:\Users\CS\Sync\Projects\GitHub\LuaEx\README.md
   Its naming, formatting and coding conventions matter. It is outside the Studio repository.
4. Confirm what was actually read. Report inaccessible files or other gaps instead of claiming complete reading.
5. Read the actual APIs, framework implementations and callers involved in the next change. Do not implement from this handoff alone.

Permission and preservation requirements:

- Code edits require explicit, file-specific user permission.
- Permission for one file does not authorize changes to another file.
- This handoff is documentation, not authorization to implement its recommendations.
- Preserve existing user work. No unsolicited cleanup, refactoring, renaming, formatting, backups or compatibility changes.
- Disclose known consequences before requesting edit permission.
- Ask when a contract or decision is unclear. Distinguish facts, proposals and unverified behavior.
- Use existing systems rather than inventing replacements for available APIs.
- Do not use JSON where Lua will work.
- Work in the current chat unless an applicable higher-priority requirement mandates another project chat. User rule 19 authorizes that specific exception and requires the receiving chat to read the project Markdown and LuaEx README, then explicitly confirm completion. It does not authorize optional delegation.
- Normal work belongs on the real system; code tests must be isolated and must not alter real game data.
- Remove temporary profiling instrumentation and artifacts introduced by any later profiling work. Do not remove unrelated existing files.
- Never claim that a build, test, application interaction or visual review passed unless it actually did.

LuaEx conventions include typed variable prefixes, underscore-prefixed file-local variables, PascalCase exported modules/classes and camelCase functions where applicable. Only functions embedded within another function receive the `f` prefix. Inspect nearby project code before editing; the Rust prototype currently contains mixed naming styles. Do not perform an unsolicited naming cleanup.

For legacy wxLua work, inspect the bundled bindings. The colour-based wxPen constructor requires colour, width AND style. A Lua protected call does not guarantee containment of a native callback failure.

## 2. Locations and project boundaries

Repository root:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio

Rust application:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\Card Forge Studio Rust

Existing Lua/wxLua application:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\Card Forge Studio

Requested permanent handoff location:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\RUST HANDOFF.md

This handoff is being delivered in the chat. The file above has NOT been created by this work.

The checked branch was Experimental. The repository status command reported no changes before writing this handoff. The latest commit returned for the Rust folder was 6fb4e36, titled “Optimization.” That commit title does not establish which features were completed or tested.

The Rust plugin folder contains shared junctions:

| Plugin | Actual target |
| --- | --- |
| LuaEx | C:\Users\CS\Sync\Projects\GitHub\LuaEx\LuaEx |
| CoG | C:\Users\CS\Sync\Projects\GitHub\CoG\cog |
| Dox | C:\Users\CS\Sync\Projects\GitHub\Dox\dox |

Editing through these junctions changes shared projects. Studio authorization does not automatically authorize LuaEx, CoG or Dox edits. Do not mistake the junctions for independent bundled copies.

## 3. Objective and architecture established by the source

The current implementation is a Rust-hosted version of Card Forge Studio that retains Lua application and game logic.

The source establishes this division:

- Rust creates desktop windows and controls.
- Lua supplies the current main-window declaration and action names.
- Rust embeds Lua and initializes the existing LuaEx framework.
- Lua orchestrates game/card-set loading and existing CSV processing.
- Rust supplies native image, font-mask and text-material rendering.
- Existing game scripts, CSV data, configuration and style files remain inputs.

This is not currently a complete replacement for Studio.

The prior development chat reportedly froze before producing a handoff. Its exact decisions, successful tests and intended next task have not been recovered. The architecture above is supported by current source; it is not a reconstruction of every conversation from that session.

### Cargo structure

The workspace has two members:

| Component | Role |
| --- | --- |
| Src/Host | Desktop application, embedded Lua, native bindings and data windows |
| Src/Native | Canvas, images, fonts, text masks and built-in material rendering |

Host dependencies declared in its manifest:

- cfs-native
- mlua 0.11 with lua54 and vendored features
- eframe 0.33 with default_fonts, glow, x11 and wayland features
- rfd 0.15
- Build dependencies cc 1 and lua-src pinned to 550.0.0

Native dependencies declared in its manifest:

- image 0.25 with PNG, JPEG, BMP, GIF, TIFF and WebP support
- fontdue 0.9
- fontdb 0.24

Both packages use Rust edition 2024. Cargo.lock exists.

The current card renderer builds CPU-side RGBA images. The host uploads the completed image to an egui texture for presentation. Enabling the glow window backend does not mean the card image/effect calculations are GPU shaders.

## 4. What exists and what is connected

“Implemented” below means code was inspected. It does not mean runtime correctness or visual parity was verified during this handoff.

### Desktop host and Lua layout

Files:

- Src/Host/Host.rs
- Scripts/Layout/Main.lua

Implemented:

- Main-window title and dimensions loaded from Lua.
- Lua-declared menu and control labels/action names.
- Native folder/file dialogs.
- Open-game action and card-set discovery.
- Card-set menu entries.
- Separate Base Data and Final Data windows.
- Standalone Lua drawing-script loading and execution.
- Upload of the canvas to the preview texture.
- Saving the current preview image.
- Read-only source window.
- Status text and migration-status window.

Limitations:

- The Lua layout is a limited declaration for the current host, not a complete generic UI framework.
- Tools has no implemented actions in the inspected layout.
- Front and Back controls are present but disabled by current host logic.
- Reload is enabled for standalone scripts, not loaded card-set rendering.
- The source view is explicitly read-only.
- The migration-status message says card-set loading is not ported, although a partial loading path now exists. Treat actual source wiring as more precise than that message.

### Embedded Lua and framework integration

Files:

- Src/Host/Runtime.rs
- Src/Host/Framework.rs
- Src/Host/Build.rs
- Src/Host/LuaExNative/Filesystem.cpp
- Src/Host/LuaExNative/Runtime.c

Implemented:

- Host Lua state and per-runtime canvas/log storage.
- LuaEx initialization through require("LuaEx.init").
- Native LuaEx filesystem and LXC entry points supplied by the host.
- Build script compiles local native-helper sources using Lua 5.4 headers.
- Resource reading and existence checks.
- Canonical path containment checks for resource access.
- Native log collection.
- Lua-facing rendering bindings.

Important boundary:

Framework.rs intercepts package.loadlib and supplies only the two recognized LuaEx native entry points. Other external native modules are not enabled by that mechanism. Existing wxLua-dependent modules cannot simply be loaded unchanged and assumed to work.

The host deliberately uses Lua with debug access because LuaEx requires it. Game scripts are trusted executable code. Resource-path checks do not make the entire Lua runtime a security sandbox.

### Game and card-set loading

Files:

- Scripts/Application/Bootstrap.lua
- Scripts/Application/Session.lua
- Src/Host/Runtime.rs

Implemented loading sequence:

1. Initialize LuaEx and CoG.
2. Establish FTCSV, processing constants, resource access and logging.
3. Read game Styles.ini into style records when present.
4. Initialize UserEnv.
5. Read card-set Info.ini and canvas dimensions.
6. Load game Scripts/CFG.lua and Scripts/ENV.lua.
7. Load optional game Scripts/Effects.lua.
8. Load RowProc.lua.
9. Parse Data.csv and optional Columns.csv.
10. Create the existing CSV processing model.
11. Load Draw.lua and DrawBack.lua as callbacks.
12. Create the shared Lua DataSession.
13. Return the model, callbacks, view, original CSV source and set path.

The host lists directories under the selected resource root's CardSets folder and reads their Info.ini names.

The selected folder is expected to be the game RESOURCE ROOT containing CardSets, Scripts and Styles.ini, rather than an arbitrary parent folder.

Loading does not itself save CSV or metadata.

### CSV processing and source-row identity

Files:

- Scripts/ProcSys/CSV.lua
- Scripts/Windows/DataSession.lua

These files were hash-compared with the existing application's corresponding files and were identical at inspection time.

The CSV model already provides:

- Column metadata parsing and validation.
- Code-column handling.
- Base-to-final row processing.
- Preserved code-cell return values.
- Row editing with restoration of the old base value when processing fails.
- Selected render-row publication.
- Temporary row selection with restoration through withRow.

Important contract:

Final-grid strings are not necessarily the values to draw. Code-column cells may display COMPILED while the actual render value is stored in codeReturns. Use the CSV model's selection/render-row mechanism instead of rebuilding a draw row from the Rust display strings.

DataSession already contains Lua logic for:

- Shared source-row selection.
- Sorting and filtering.
- Search.
- Scroll notifications.
- Dirty state.
- Editing callbacks.
- Structural changes through callbacks.
- Temporary preview stacking.
- Save through an explicit callback.

Their presence in Lua does not mean the Rust UI exposes those operations.

### Rust data windows

File:

- Src/Host/DataWindows.rs

Implemented:

- Copies headers, base/final display strings and visible source indices.
- Displays separate native viewports, with an embedded-window fallback.
- Shares selected source-row state.
- Queues selection events for execution on the host thread.
- Avoids calling Lua from the deferred viewport while holding the state lock.

Current host selection path:

Rust row selection
→ Lua View.select(sourceRow, 1)
→ CSV model select
→ UserEnv render row and Forge active row

The host then updates status text. It does not invoke the selected set's Draw or DrawBack callback or update the card preview.

Editing, saving, sorting/filtering controls, stack controls and complete view resynchronization are not connected in the inspected Rust window implementation.

### Image rendering

Files:

- Src/Native/Native.rs
- Src/Native/Images.rs
- Src/Host/ImageBindings.rs
- Scripts/Application/ImagePath.lua

Implemented APIs:

- Forge.Clear
- Forge.SetCanvasSize
- Forge.DrawRectangle
- Forge.DrawImage
- Forge.DrawImageCropped
- Forge.DrawImageOval
- Forge.DrawImageCircular
- Forge.DrawImageTinted

Implemented mechanisms:

- RGBA canvas and alpha compositing.
- Fractional image placement and rotation.
- Premultiplied-colour sampling during transformed composition.
- Centered rectangular/oval/circular crop variants.
- Whole-image and selective tint.
- Missing-image fallback.
- Source cache keyed by canonical path and file metadata.
- Derived-image variants, cleared when the source changes.
- A maximum of 64 variants per source before that variant map is cleared.
- Output-size checks.
- PNG/image saving through the image library.

Runtime and pixel parity with the old renderer remain unverified in this handoff.

### Fonts, text and material effects

Files:

- Src/Native/Fonts.rs
- Src/Native/Text.rs
- Src/Native/TextEffects.rs
- Src/Host/TextBindings.rs
- Src/Host/CustomEffects.rs

Implemented:

- Lazy system/application font discovery.
- Family, bold and italic selection.
- Cached typefaces.
- Glyph measurement and raster masks through fontdue.
- Native stamped-material distance/shading calculations.
- Built-in Stamped and StampedSilver rendering.
- Forge.DrawTextEffect binding.
- Native.MeasureText binding.
- Additional low-level Forge.RenderText binding.
- Custom Lua Shade callbacks with Alpha/Distance mask sampling.

Important limitations:

- This is not the complete FontStyle renderer.
- TextBindings reads Family, Size, Bold and Italic; it does not implement the full existing Style appearance.
- The bootstrap style records do not implement the existing complete inheritance/alias/rendering system.
- General Forge.DrawText, DrawTextCurved, DrawStyledText and DrawStyledTextFit are not registered by the inspected native bridge.
- Forge.GetOutputInfo is also absent from the inspected registrations.
- Existing UserEnv documentation/references to these names do not create the missing implementations.
- Custom effects declaring NeedsSignedDistance are explicitly rejected.
- Built-in stamped effects stay in Rust; custom Shade callbacks still cross into Lua per pixel.
- Native masks use a different font rasterizer. Matching material equations does not establish matching glyph shapes, spacing, bounds or final card output.

The original Forge.lua contains a deferred design note about applying named effects after complete Style rendering, and an alternative custom Style-effect registration design. That note explicitly leaves the architecture undecided. Do not silently treat either alternative as approved for this migration.

### Completion discovery

Files:

- Scripts/Application/Completions.lua
- Scripts/Globals/UserEnv.lua

Implemented:

- Existing UserEnv completion-name discovery.
- Revision-based invalidation.
- On-demand completion generation and sorting.
- Rust-specific replacement of old Autocomplete references.

Not implemented in the inspected host:

- An editable code editor consuming these completions.
- Suggestion popup, documentation panel or complete editor workflow.

## 5. Existing files that are not evidence of a completed port

The Rust folder also contains large parts of the prior application:

- Forge.lua and FontStyle.lxc.
- ProcSys and saving services.
- Existing Windows modules.
- Exporters and package import/export.
- Manual editor/export files.
- Style editor.
- Tutorials, documentation and wiki code.
- Keybindings and window-state code.
- Print overlays.
- Live file/folder repository code.

Many retain wxLua dependencies. Their presence is a source/reference inventory, not proof that the Rust host can execute them.

Specific comparisons:

- ProcSys/CSV.lua: identical to the old application's copy.
- Windows/DataSession.lua: identical.
- ProcSys/Save.lua: identical and still requires wx.
- TextEffects.lua: identical.
- Globals/UserEnv.lua: changed to use native services and Application.Completions.
- Globals/ImportSystem.lua: adapted to host resource reads.

Do not migrate by removing working legacy features merely because their Rust equivalents are unfinished.

## 6. Concrete unfinished work

### A. Complete selected-card rendering

The most immediate integration gap is between selecting a processed row and drawing its card.

Needed:

- Invoke the loaded front/back callback with the correct existing drawing contract.
- Preserve the selected source row and code-return values.
- Define the Rust-backed equivalent of the old drawing context where required.
- Clear/prepare the canvas consistently.
- Publish the resulting texture.
- Handle callback failures without leaving stale or partially changed state.
- Connect face selection and loaded-set reload behavior.
- Preserve temporary-row restoration for export and other offscreen work.

Simply executing Draw.lua is insufficient: ordinary card-set Draw.lua returns a function. The standalone script runner executes the chunk but does not implement the card-set callback pipeline.

### B. Complete rendering/API compatibility

Needed before broad real-card compatibility can be claimed:

- General plain text drawing.
- Styled text, mixed markup, wrapping and fit.
- Curved text.
- Complete style lookup, aliases and inheritance.
- Font spacing and measurement compatibility.
- Colours and dynamic configuration-backed values.
- Background, gradient, outline, shadow, glow, extrusion and other supported Style effects.
- Rendering context/output information and required transforms.
- Complete custom-effect contract, including signed-distance requirements where supported.
- Preview/export parity and error behavior.
- Resource/cache invalidation across style, font, image, effect and game changes.

Read the actual old Forge, FontStyle and TextEffects implementations before choosing how to port these contracts.

### C. Complete data editing and persistence

Needed:

- Editable Base Data controls.
- Final Data remaining appropriately read-only.
- Code-cell editor and original encoding/return-value behavior.
- Typed-column controls and metadata editing.
- Add/remove/rename operations and structural callbacks.
- Sorting/filtering/search UI using source-row identity.
- Refresh of Rust snapshots after Lua changes.
- Dirty indicators and unsaved-change handling.
- Explicit save callback.
- Existing conflict detection, staged writes, CSV round-trip validation and backup behavior.
- Save-failure recovery.
- Live external-file changes and conflict handling.

ProcSys/Save.lua cannot simply be called as-is in the current host because it still depends on wx.

### D. Complete application lifecycle and tools

Needed for Studio feature coverage:

- Game/card-set create, close, load and information workflows.
- Proper game/set transition cleanup.
- Editable game and card-set source editors.
- Undo/redo, find/replace, autocomplete and reference UI.
- Style editor.
- Log window and useful error presentation.
- Options, shortcuts, persistent window state and appearance.
- Preview guides, print overlays and composition controls.
- Existing card/data exporters and export selection/options.
- Project/package import/export.
- Manual editor, appearance and manual export.
- Wiki, mechanics tools, tutorials and documentation actions.

This list describes remaining migration coverage, not an instruction to implement all of it in one change.

### E. Packaging and platform validation

Needed:

- Reproducible build and launch instructions verified on the actual toolchain.
- Runtime resource-root discovery suitable for installation.
- Clear dependency packaging instead of accidental reliance on shared junctions.
- Native helper version/ABI maintenance.
- Release artifact and icon/resource integration.
- Windows runtime validation.
- Separate Linux/macOS build and runtime validation before support claims.

The current default application root is derived from CARGO_MANIFEST_DIR. CFS_RUST_ROOT can override it. Relocatable packaging is not established by that development default.

## 7. Source-visible issues requiring follow-up

These are inspection findings or risks, not reproduced runtime defects:

- Opening another game clears the host's active set and preview, but the inspected openGame branch does not clear the old DataWindows snapshot.
- Opening a standalone script replaces the runtime without clearly clearing all game/card-set state. Mixed-mode state deserves review.
- A malformed set directory can cause discovery to return an error; per-set recovery is not evident in the inspected loop.
- The style bootstrap retains raw style values rather than the complete existing resolved Style model.
- DataWindows takes snapshots; future edits require explicit synchronization back into both windows.
- Source edits are intentionally disabled.
- The migration-status wording is stale relative to partial set-loading code.
- External native-module compatibility is limited by the package.loadlib interception.
- Current resource checks do not establish a sandbox for arbitrary game scripts.

Do not fix these opportunistically while working on another approved change. Confirm behavior and obtain the appropriate file permissions.

## 8. Verification evidence and limits

### Performed during this handoff

- Read the project capitalized Markdown files in the repository root and physical subfolders, including the Rust folder, original application, Engine and dev material.
- Read the external LuaEx README.
- Inspected Cargo manifests and the host/runtime/framework source.
- Inspected the application bootstrap/session/completion modules.
- Inspected Rust data windows, image bindings, text bindings and custom effects.
- Inspected native canvas, image, font, text-mask and stamped-material code.
- Inspected the material-reference generator and comparator.
- Inspected the relevant existing CSV/DataSession and drawing contracts.
- Compared selected original/Rust Lua files by hash and reviewed the UserEnv diff.
- Checked repository status, branch and the Rust-folder commit reference.
- Confirmed cargo and rustc command paths are available.

### Not performed during this handoff

- No Cargo build or check.
- No Rust test execution.
- No Lua test execution.
- No application launch.
- No real game/card-set load.
- No material comparison execution.
- No preview/export comparison.
- No profiling or measured speedup.
- No Windows visual acceptance.
- No Linux/macOS verification.
- No code changes.
- No commits or pushes.

Previous chat test successes have not been recovered. Legacy Markdown test reports apply to the implementations and dates they describe; they do not verify this Rust host.

### Existing executable checks

Host.rs contains these command modes:

| Mode | What its source checks |
| --- | --- |
| --check | Initializes the host runtime, draws a small red rectangle and checks one pixel |
| --check-framework | Initializes LuaEx and checks selected framework/native-I/O functionality |
| --check-set | Loads and processes a set, compares base/final row counts and reports collected messages |
| --render | Executes a standalone Lua drawing script and saves the canvas |

Limits:

- --check is not a full rendering regression suite.
- --check-framework is not a complete LuaEx test suite.
- --check-set does not render a selected card or prove that all code cells processed without warnings.
- --render is a standalone-script path, not the complete card-set rendering path.

### Material parity fixture

Files:

- Tests/GenerateMaterialReference.lua
- Tests/MaterialParity.rs

The Lua generator:

- Uses the original wxLua runtime and TextEffects source.
- Adds capture logic only to the source text loaded in memory.
- Writes a caller-owned alpha mask and reference RGBA bytes.
- Prints mask dimensions and font height.

The Rust comparator:

- Reads that same alpha mask.
- Computes the native material at scale 3.
- Requires exact reference length and RGBA-byte equality.
- Writes an output image only after comparison succeeds.
- Reports its measured distance/shading duration.

This isolates material calculations from rasterizer differences. Even a passing result would not prove fontdue/wx glyph parity, full Style parity or complete card rendering. No passing result was established during this handoff.

## 9. Build and check entry points for the next authorized session

Run from:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\Card Forge Studio Rust

Commands derived from the checked manifests and CLI parser:

    cargo check --locked --workspace

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --check

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --check-framework

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --check-set "<isolated game resource root>" "CardSets/<set folder>"

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --render "<standalone draw script>" "<isolated output.png>"

    cargo run --locked -p cfs-host --bin card-forge-studio-rust

These commands were not executed here. Replace placeholders with verified fixture paths. Use isolated test data and an appropriate isolated build-output location.

Prerequisites include:

- A Rust toolchain supporting edition 2024.
- The declared Cargo dependencies, cached or obtainable with authorized network access.
- A C/C++ compiler compatible with the native-helper build.
- The current application resources and valid plugin junction targets.
- Required fonts for the chosen fixtures.
- For the Lua reference generator, the original Studio wxLua runtime and its DLL working-directory requirements.

The Rust folder's Bin listing contained lua.exe and lua54.dll. That listing does not establish a built Rust application executable.

## 10. Recommended next step

Recommendation: establish a verified baseline, then complete one selected-card preview path before extending the editor.

This order is a recommendation from the current source, not a recovered decision from the frozen chat.

### Step 1 — Establish baseline without modifying live games

- Complete the required reading.
- Record current working-tree state and dependency junction targets.
- Build/check the existing workspace in an isolated environment.
- Run the existing --check and --check-framework modes.
- Run --check-set against a copied representative game/set.
- Inspect every logged message, not only the process exit code.
- Record actual results and any prerequisite failures.

### Step 2 — Trace one representative card's rendering contract

Read:

- Rust Src/Host/Host.rs and Runtime.rs.
- Rust Scripts/Application/Session.lua and Bootstrap.lua.
- Rust Scripts/ProcSys/CSV.lua.
- Rust Scripts/Windows/DataSession.lua.
- Existing Studio Scripts/Forge.lua and FontStyle.lxc.
- Existing Studio Scripts/TextEffects.lua as needed.
- The chosen game's Draw.lua, DrawBack.lua, styles, configuration, environment and code-cell dependencies.

Determine:

- The callback arguments used by that game.
- Which Forge functions it calls.
- Which style features it requires.
- How the processed row and code returns reach drawing.
- Which required operations are currently absent from the Rust bridge.

### Step 3 — Present a concrete file-specific implementation scope

Likely areas include:

- Src/Host/Host.rs for invoking set rendering and updating preview/face controls.
- Src/Host/Runtime.rs for a callable set-render operation if required.
- Scripts/Application/Session.lua if Lua orchestration needs extension.
- Specific rendering/binding files for missing APIs required by the selected fixture.

This is not an approved file list. Determine the actual smallest complete change after tracing the contracts, explain its consequences, and obtain permission for every affected file.

### Step 4 — Acceptance criteria for that increment

- Opening a fixture game and set succeeds.
- Selecting a source row in either grid renders that row.
- Code-cell return values reach drawing correctly.
- Switching front/back invokes the corresponding callback.
- Repeated selection does not retain stale row/face pixels.
- Drawing failures leave state recoverable and produce useful diagnostics.
- Switching games or sets does not leave stale active data.
- No live game data is modified.
- The user reviews visual output.
- Any comparison claim identifies exactly which rendering features and fixtures were covered.

Only after that increment is verified should editing/saving and further Studio UI migration proceed in separately authorized stages.

## 11. What the next chat must not assume

- A copied module is not necessarily integrated.
- A menu label is not an implemented feature.
- A loaded Draw callback has not necessarily been invoked.
- Processed row counts do not prove successful drawing.
- A material comparison does not prove font or Style equivalence.
- A clean checkout does not prove runtime correctness.
- The Rust app is not yet a complete Studio replacement.
- The prior chat's exact intentions and test outcomes remain unavailable.
- This handoff authorizes no code edits.
## 2. Project locations and boundaries

Repository root:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio

Rust application:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\Card Forge Studio Rust

Existing Lua/wxLua application:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\Card Forge Studio

External LuaEx conventions:

C:\Users\CS\Sync\Projects\GitHub\LuaEx\README.md

Requested handoff file:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\RUST HANDOFF.md

This document is delivered in the chat. The requested file has not been written by this session.

The checked branch was Experimental. Git status reported no changes before this handoff. The latest commit returned for the Rust folder was 6fb4e36, “Optimization.” Neither the clean status nor that commit title establishes functionality or successful testing.

Shared plugin junctions:

| Plugin | Target |
| --- | --- |
| LuaEx | C:\Users\CS\Sync\Projects\GitHub\LuaEx\LuaEx |
| CoG | C:\Users\CS\Sync\Projects\GitHub\CoG\cog |
| Dox | C:\Users\CS\Sync\Projects\GitHub\Dox\dox |

Editing through these paths changes shared projects. Do not treat them as independent copies or assume Studio permission authorizes changes to them.

## 3. Architecture and intended direction

The current source establishes a Rust-hosted Studio retaining Lua application and game logic:

- Rust creates desktop windows and controls.
- Lua declares the current main-window layout and action names.
- Rust embeds Lua and initializes LuaEx.
- Lua orchestrates game/card-set loading and CSV processing.
- Rust performs native image, font-mask and material rendering.
- Existing Lua scripts, CSV data, configuration and styles remain game inputs.

This is an incomplete migration, not a finished Studio replacement.

The previous development chat reportedly froze without producing a handoff. Its exact decisions and test results have not been recovered. The following describes inspected source, not invented history.

### Workspace

| Component | Responsibility |
| --- | --- |
| Src/Host | Desktop host, embedded Lua, bindings and data windows |
| Src/Native | Canvas, images, fonts, text masks and materials |

Host dependencies:

- cfs-native
- mlua 0.11, using lua54 and vendored features
- eframe 0.33, using default_fonts, glow, x11 and wayland
- rfd 0.15
- Build dependencies cc 1 and lua-src =550.0.0

Native dependencies:

- image 0.25, supporting PNG, JPEG, BMP, GIF, TIFF and WebP
- fontdue 0.9
- fontdb 0.24

Both packages use Rust edition 2024. Cargo.lock exists.

Card rendering currently produces CPU-side RGBA images. The host uploads completed images to an egui texture. The glow presentation backend does not mean card-material calculations run as GPU shaders.

## 4. Implemented source and connected behavior

“Implemented” means inspected code exists. Runtime correctness and visual parity were not tested during this handoff.

### Host and layout

Files:

- Src/Host/Host.rs
- Scripts/Layout/Main.lua

Implemented:

- Lua-loaded title, window dimensions, menus and control actions.
- Native file/folder dialogs.
- Open-game and card-set discovery.
- Card-set menu entries.
- Separate Base Data and Final Data windows.
- Standalone drawing-script execution.
- Canvas upload to the preview texture.
- Preview image saving.
- Read-only source view.
- Status and migration-status windows.

Incomplete:

- Front/Back controls are present but disabled.
- Reload operates on standalone scripts, not loaded card-set rendering.
- Source editing is disabled.
- Tools has no implemented actions in the inspected layout.
- The migration-status wording understates the partial card-set loading already present.
- The current Lua layout mechanism is limited to the host’s supported declarations; it is not a complete generic UI system.

### Embedded Lua and framework integration

Files:

- Src/Host/Runtime.rs
- Src/Host/Framework.rs
- Src/Host/Build.rs
- Src/Host/LuaExNative/Filesystem.cpp
- Src/Host/LuaExNative/Runtime.c

Implemented:

- Host Lua state, canvas and log storage.
- Initialization through require("LuaEx.init").
- Native LuaEx filesystem and LXC entry points supplied by the host.
- Build-time compilation of local native helper sources using Lua 5.4 headers.
- Resource reading and existence checks.
- Canonical resource-path containment.
- Lua-facing image/text bindings.

Framework.rs intercepts package.loadlib and supplies only two recognized LuaEx entry points. Other native modules are not enabled through that mechanism. Existing wxLua modules cannot simply be loaded and assumed compatible.

The host deliberately enables Lua debug access for LuaEx. Game scripts remain trusted executable code. Resource-path checks do not sandbox arbitrary Lua execution.

### Game/card-set loading

Files:

- Scripts/Application/Bootstrap.lua
- Scripts/Application/Session.lua
- Src/Host/Runtime.rs

Current loading sequence:

1. Initialize LuaEx and CoG.
2. Establish FTCSV, processing constants, resource access and logging.
3. Read Styles.ini into style records when present.
4. Initialize UserEnv.
5. Read card-set Info.ini and canvas dimensions.
6. Load game Scripts/CFG.lua and Scripts/ENV.lua.
7. Load optional Scripts/Effects.lua.
8. Load RowProc.lua.
9. Parse Data.csv and optional Columns.csv.
10. Construct the existing CSV processing model.
11. Load Draw.lua and DrawBack.lua callbacks.
12. Construct the Lua DataSession.
13. Return the model, callbacks, view, original CSV and set path.

The chosen folder must be the game resource root containing CardSets, Scripts and the relevant game files.

Loading does not itself save CSV or metadata.

### CSV and row identity

Files:

- Scripts/ProcSys/CSV.lua
- Scripts/Windows/DataSession.lua

Both were hash-compared with the existing application and were identical at inspection.

The CSV model provides:

- Column metadata.
- Code-column handling.
- Base-to-final processing.
- Preserved code-cell return values.
- Editing with restoration of the old base value on processing failure.
- Render-row selection.
- Temporary row selection/restoration through withRow.

Do not draw from Rust grid display strings. Code cells may display COMPILED while their actual render values are stored in codeReturns. Use the existing selection/render-row contract.

DataSession already contains Lua mechanisms for selection, search, sorting/filtering, scroll notifications, dirty state, edit callbacks, structural callbacks, temporary stacking and saving through an explicit callback.

Those mechanisms are not all connected to Rust controls.

### Data windows and selection

File:

- Src/Host/DataWindows.rs

Implemented:

- Snapshots of headers, base/final strings and visible source indices.
- Separate viewports with an embedded fallback.
- Shared selected source-row state.
- Selection events queued for the host thread.
- No Lua callbacks inside deferred viewport rendering while holding its state lock.

Current selection flow:

Rust selection
→ View.select(sourceRow, 1)
→ CSV selection
→ UserEnv render row and Forge active row

The host then changes status text.

It does not call the selected set’s Draw/DrawBack callback or refresh its preview.

Not connected:

- Cell editing and saving.
- Sorting/filtering/search controls.
- Stack controls.
- Full synchronization after Lua-side changes.

### Images and canvas

Files:

- Src/Native/Native.rs
- Src/Native/Images.rs
- Src/Host/ImageBindings.rs
- Scripts/Application/ImagePath.lua

Registered APIs include:

- Forge.Clear
- Forge.SetCanvasSize
- Forge.DrawRectangle
- Forge.DrawImage
- Forge.DrawImageCropped
- Forge.DrawImageOval
- Forge.DrawImageCircular
- Forge.DrawImageTinted

Implemented mechanisms:

- RGBA canvas and compositing.
- Fractional image positioning and rotation.
- Premultiplied-colour sampling for transformed composition.
- Centered crop variants.
- Whole-image and selective tint.
- Missing-image fallback.
- Source caching using canonical path and file metadata.
- Derived variants invalidated with source changes.
- A maximum of 64 variants per source before clearing that variant map.
- Output-size checks and image saving.

Pixel parity with the previous renderer remains unverified.

### Fonts, text and effects

Files:

- Src/Native/Fonts.rs
- Src/Native/Text.rs
- Src/Native/TextEffects.rs
- Src/Host/TextBindings.rs
- Src/Host/CustomEffects.rs

Implemented:

- Lazy system/application font discovery.
- Family, bold and italic selection.
- Typeface caching.
- Measurement and glyph masks using fontdue.
- Native stamped-material distance/shading calculations.
- Stamped and StampedSilver.
- Forge.DrawTextEffect.
- Native.MeasureText.
- Low-level Forge.RenderText.
- Lua custom Shade callbacks with Alpha/Distance sampling.

Limitations:

- This is not the complete FontStyle renderer.
- TextBindings reads Family, Size, Bold and Italic; it does not render all existing Style properties.
- Bootstrap style records do not reproduce complete Style inheritance and aliases.
- General Forge.DrawText, DrawTextCurved, DrawStyledText and DrawStyledTextFit are not registered by the inspected native bridge.
- Forge.GetOutputInfo is absent from the inspected registrations.
- UserEnv references/documentation do not implement those missing functions.
- NeedsSignedDistance custom effects are explicitly rejected.
- Built-in materials stay in Rust; custom Shade callbacks still cross into Lua per pixel.
- Different font rasterizers can produce different glyphs, spacing and bounds despite identical material equations.

The original Forge.lua contains deferred discussion of applying named effects after full Style rendering and an alternative custom Style-effect registration system. Neither alternative is established as the approved Rust architecture.

### Completions

Files:

- Scripts/Application/Completions.lua
- Scripts/Globals/UserEnv.lua

Implemented:

- Existing completion discovery.
- Revision invalidation.
- On-demand generation and sorting.
- Replacement of old Autocomplete references with Application.Completions.

The Rust host does not yet provide an editable code editor consuming this system.

## 5. Copied legacy code is not completed migration

The Rust folder contains previous Studio modules for:

- Forge and FontStyle.
- Processing and saving.
- Native windows.
- Exporters and package import/export.
- Manuals and appearance.
- Style editing.
- Tutorials, documentation and wiki.
- Keybindings and window state.
- Print overlays.
- Live file/folder repositories.

Many still depend on wxLua. Their presence does not establish Rust integration.

Checked comparisons:

| File | Inspection result |
| --- | --- |
| ProcSys/CSV.lua | Identical to existing application |
| Windows/DataSession.lua | Identical |
| ProcSys/Save.lua | Identical; still requires wx |
| TextEffects.lua | Identical |
| Globals/UserEnv.lua | Adapted for native services and Application.Completions |
| Globals/ImportSystem.lua | Adapted for host resource reads |

## 6. Remaining work

### Selected-card rendering

Complete the connection between processed-row selection and card preview:

- Invoke the correct front/back callback.
- Preserve source-row identity and code-return values.
- Supply the required existing drawing-context contract.
- Prepare/clear the canvas consistently.
- Publish the texture.
- Preserve recoverable state on errors.
- Connect front/back and loaded-set reload.
- Preserve temporary-row restoration for exports.

Executing Draw.lua alone is insufficient. Standard set scripts return a function; the standalone script path does not implement the set callback pipeline.

### Rendering compatibility

Remaining coverage includes:

- Plain text, styled text, wrapping and fit.
- Curved text.
- Style aliases and inheritance.
- Spacing and measurement.
- Dynamic configuration-backed colours.
- Gradients, backgrounds, outline, shadow, glow, extrusion and other supported effects.
- Drawing-context/output information and transforms.
- Complete custom-effect contracts.
- Preview/export consistency.
- Cache invalidation and cleanup across file, style, effect and game changes.

Read actual Forge, FontStyle and TextEffects contracts before implementation.

### Editing and persistence

Remaining:

- Editable Base Data and appropriately read-only Final Data.
- Code-cell editing and encoding.
- Typed-column controls.
- Structural changes.
- Search/sort/filter UI.
- Rust snapshot refresh after Lua changes.
- Dirty indicators and unsaved-change protection.
- Explicit save callbacks.
- Existing conflict detection, staging, round-trip validation and backups.
- Save-failure recovery.
- External file updates and conflict handling.

The existing Save module still requires wx and is not a ready-to-call Rust persistence solution.

### Application workflows

Remaining migration coverage includes:

- Game/set creation, closing, information and complete loading workflows.
- Transition cleanup.
- Source editors, undo/redo, find/replace and completions.
- Style editor.
- Log and diagnostic UI.
- Options, shortcuts and persistent window state.
- Preview guides, overlays and composition.
- Card/data exporters and selection/options.
- Package import/export.
- Manual editor, appearance and export.
- Wiki, mechanics tools, tutorials and documentation.

This inventory is not authorization to implement everything at once.

### Packaging and platforms

Remaining:

- Verified reproducible build/run instructions.
- Installation-relative resource discovery.
- Dependency packaging independent of development junctions.
- Native helper ABI/version maintenance.
- Release resources and icons.
- Windows runtime validation.
- Separate Linux/macOS validation before support claims.

The default root uses CARGO_MANIFEST_DIR; CFS_RUST_ROOT overrides it. That development mechanism does not establish relocatable packaging.

## 7. Follow-up risks visible in source

These have not been reproduced as runtime defects:

- Opening another game clears host set/preview state but does not visibly clear the old data-window snapshot in the inspected branch.
- Opening a standalone script replaces the runtime without clearly clearing every game/set field.
- A malformed card-set directory can abort discovery rather than being reported independently.
- Raw style records lack complete resolution semantics.
- Rust grid snapshots require explicit synchronization after mutations.
- Migration-status wording is stale.
- External native-module compatibility is limited.
- Resource containment is not a sandbox for game scripts.

Confirm behavior and obtain relevant file permissions before fixing these.

## 8. Verification record

Performed:

- Required project Markdown reading and external LuaEx README reading.
- Cargo/architecture inspection.
- Host, runtime, bindings, session and native renderer inspection.
- DataSession and relevant CSV contract inspection.
- Material test-source inspection.
- Selected original/Rust comparisons.
- Git status/branch/history lookup.
- Confirmation that cargo and rustc commands are available.

Not performed:

- Cargo build/check.
- Rust or Lua test execution.
- Application launch.
- Real set loading.
- Material comparison execution.
- Preview/export comparison.
- Profiling or speedup measurement.
- Visual acceptance.
- Linux/macOS execution.
- Code changes, commits or pushes.

Prior development test outcomes were not recovered. Historical legacy test reports do not verify the Rust implementation.

### Existing host checks

| Mode | Actual check scope |
| --- | --- |
| --check | Initialize runtime, draw a rectangle and inspect one pixel |
| --check-framework | Initialize LuaEx and check selected framework/native-I/O functionality |
| --check-set | Load/process a set, compare base/final counts and report messages |
| --render | Execute a standalone drawing script and save the canvas |

None is a complete Studio regression suite.

A successful --check-set would not prove selected-card rendering or absence of code-cell warnings.

### Material parity test

Files:

- Tests/GenerateMaterialReference.lua
- Tests/MaterialParity.rs

The Lua generator uses original wxLua/TextEffects code, adds capture logic to the source loaded in memory, and writes a caller-owned mask and RGBA reference.

The Rust comparator shades that same mask at scale 3, requires matching byte lengths and exact RGBA equality, then saves its output and reports timing.

This checks material calculations independently of glyph rasterization. It does not establish font, complete Style or card-rendering parity.

No passing execution was established here.

## 9. Build and check entry points

Working directory:

C:\Users\CS\Sync\Projects\GitHub\Card-Forge-Studio\Card Forge Studio Rust

Commands derived from the inspected manifests/parser; NOT executed during this handoff:

    cargo check --locked --workspace

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --check

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --check-framework

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --check-set "<isolated game resource root>" "CardSets/<set folder>"

    cargo run --locked -p cfs-host --bin card-forge-studio-rust -- --render "<standalone script>" "<isolated output.png>"

    cargo run --locked -p cfs-host --bin card-forge-studio-rust

Replace placeholders with verified fixture paths. Keep tests and build outputs appropriately isolated.

Prerequisites:

- Edition-2024-capable Rust toolchain.
- Available Cargo dependencies.
- Compatible C/C++ build tools.
- Application resources and valid plugin targets.
- Fonts required by the fixture.
- Original Studio wxLua runtime for the reference generator, using its required DLL working directory.

The Rust Bin listing contained lua.exe and lua54.dll. It did not establish a built Rust application executable.

## 10. Recommended next step

Establish a verified baseline, then complete one selected-card preview path before expanding editing.

This is a recommendation based on inspected source, not a recovered agreement from the frozen chat.

### First: baseline

1. Complete required reading.
2. Record working-tree state and plugin junctions.
3. Build/check in an isolated environment.
4. Run --check and --check-framework.
5. Run --check-set on a copied representative game/set.
6. Inspect all logged messages.
7. Record actual results and prerequisite failures.

### Second: trace a representative card

Read:

- Rust Host.rs and Runtime.rs.
- Application/Session.lua and Bootstrap.lua.
- ProcSys/CSV.lua and Windows/DataSession.lua.
- Existing Forge.lua and FontStyle.lxc.
- TextEffects.lua where needed.
- The fixture’s Draw.lua, DrawBack.lua, styles, CFG, ENV and code-cell dependencies.

Determine callback arguments, required Forge APIs, Style features, processed-row delivery and missing bridge functions.

### Third: request a concrete file-specific change

Likely areas:

- Host.rs for callback invocation, preview and face controls.
- Runtime.rs if a render operation is needed.
- Application/Session.lua if orchestration requires it.
- Specific binding/renderer files required by the fixture.

This is not an approved edit list. Determine the actual scope, explain consequences and obtain permission for each affected file.

### Acceptance criteria

- Fixture game/set loads successfully.
- Selection in either grid renders the correct source row.
- Code-cell values reach drawing correctly.
- Front/back invokes the corresponding callback.
- Repeated selection leaves no stale row/face pixels.
- Errors preserve recoverable state and provide useful diagnostics.
- Game/set transitions leave no stale active data.
- Live game files remain untouched.
- The user reviews visual output.
- Parity claims specify exactly what was compared.

After that increment is verified, proceed with separately authorized editing/saving and further interface migration.

## 11. Do not assume

- Copied files are integrated.
- Menu labels represent completed features.
- Loaded callbacks have been invoked.
- Matching row counts prove drawing.
- Material parity proves glyph or Style parity.
- A clean checkout proves correctness.
- Previous chat tests passed.
- The Rust application is a finished Studio replacement.
- This handoff authorizes code changes.

## End of handoff

The implementation inventory and recommended next step are documented above. Runtime behavior remains unverified in this session. No code was changed, and the project-root handoff file remains unwritten.
