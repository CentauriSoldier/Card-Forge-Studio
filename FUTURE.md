# Future work

## Deferred Linux path and case audit

Deferred at the user's request on 2026-12-09. Finish the approved startup path and plugin import casing corrections separately; do not expand those corrections into the following work without file-specific approval.

- Review game and card-set directory discovery in Scripts/Globals/FS.lua: uppercasing discovered UUID folder names can lose their actual spelling on case-sensitive filesystems.
- Review case-insensitive resource containment comparisons in Scripts/Windows/DataGrid.lua, Scripts/Windows/ManualAppearance.lua and Scripts/Manual/ImagePaths.lua. Case-distinct Linux directories must not be treated as the same path.
- Review case-only destination comparisons in Scripts/Windows/StyleEditor.lua and Scripts/Manual/Documents.lua, including export destinations and chapter renames.
- Complete a broader audit of dynamically constructed and user-supplied paths on Linux. The static import audit does not establish that every dynamic path works.
- Investigate the font-size warnings observed during isolated Linux startup and verify the interface visually.
- Check the Linux native error-log destination; the earlier Windows native logging fix does not establish the Linux behavior.

Plugin names and contracts are authoritative. Preserve shared plugin behavior and standalone consumers; any additional changes require review and approval. Findings above are audit observations, not completed fixes.

## Run Bun cross-platform fonts

Deferred at the user's request on 2026-12-09. Ensure the Run Bun test game's fonts load and render correctly on Windows, Linux and macOS, with consistent family selection and card layout. Check the bundled TrueType fonts, font registration and fallback behavior before deciding whether any fonts need replacement. Investigate the reported Linux font warnings; their cause has not been established as a problem with the font files. No font changes are requested now.

## Automatic updates

Add a patcher that checks for the latest Card Forge Studio version on startup and automatically patches the application. The implementation approach remains to be decided.

## Downloadable and updatable examples

Add a menu entry for downloading example games, starting with Run Bun. Download Run Bun from its repository when the user does not already have it, and offer updates for an existing copy.

The patcher must also support updates for examples, including Run Bun. Example updates are optional: users choose whether to apply them and can decline updates to keep their own edited copy. Card Forge Studio itself updates automatically on startup.

## Optional log subentries

Implemented in the log class and log window on 2026-11-17. Note, Warning, Error and Debug return entry handles and accept an optional parent handle. The viewer has expandable branches and copies descendants with their parent. Source reviewed; runtime and visual verification remain with the user. Converting manual-export progress messages to use parent handles remains pending.

Allow each Studio log entry to have optional subentries. For example, a manual export should create one top-level entry, with steps such as reading the manual, paginating, and writing the PDF recorded beneath it. Each step should be visible without increasing the top-level entry count.

A tree view in the log window could let users expand an entry to inspect its steps or collapse it to see the main operations. Ordinary messages can remain standalone entries.

## Statistics export

Add an option to export statistics for individual card sets and entire games.
