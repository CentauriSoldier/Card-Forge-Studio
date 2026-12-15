# Card Forge Studio CLI

`cfs` runs saved Studio queries and exports from a terminal. Its own launcher skips the editor window and desktop instance check. The CLI embeds the Lua command files and loads Studio's runtime and processing services relative to its installed location. Keep the executable inside the Studio distribution.

## Build

Use CMake 3.20 or newer, a C11 compiler, the matching Lua 5.4.9 headers from Wx Builder, and Studio's native Lua and wxLua runtime for the target OS. Run from this source directory.

| Platform | Command | Installed under Card Forge Studio |
| --- | --- | --- |
| Windows x64, Visual Studio with C++ tools | `WIN\build.cmd` | `CLI/WIN/cfs.exe` |
| Linux, GCC or Clang | `bash LINUX/build.sh "/path/to/Wx Builder"` | `CLI/LINUX/cfs` |
| macOS, Xcode command-line tools | `bash MAC/build.sh "/path/to/Wx Builder"` | `CLI/MAC/cfs` |

Windows uses the WX_BUILDER environment variable, defaulting to the user's Sync/Projects/Wx Builder directory. Supply CMake overrides such as `-DLUA_INCLUDE=...` and `-DLUA_LIB=...` after the build arguments for alternate layouts. Rebuild after changing embedded Lua. The platform scripts install locally without changing PATH. Use the full executable path or add its containing folder to your shell's PATH. Commands using wxLua can require a graphical session.

## Interface design

Make each command easy to discover and its output easy to scan. Use plain language, clear labels and consistent spacing. Give a useful example in help and tell users how to correct invalid input.

Use the shared table formatter for related terminal data. Give each column a short heading and size it to its longest value. Keep names and identifiers separate and show units for dimensions. Preserve scrollback unless the user runs `clear`.

Keep batch, piped and redirected output stable for scripts. Preserve field order and tab separators without decorative headings, prompts or welcome messages.

### Game and card-set context

All project file operations require a game. Keep game discovery and selection available before a game is active. Start at the game root after `use game` and in the selected set's folder after `use set`. A new game selection clears the set. Directory navigation changes only the session folder. It never changes the selected set or the host shell's working directory.

Resolve relative file operations from this session folder and keep them within the active game, including through linked folders. Apply the same rule to both source and destination for any future copy or move command. An explicit game path selects a root. The batch input file belongs to the calling shell.

Exports use the active or explicitly specified game and set. Start with Studio's existing saved folder for that set and format, falling back to the game's `Exports` folder. A relative `--out` stays below this destination regardless of `cd`. Only a full absolute `--out` redirects an export elsewhere. CLI overrides never update the saved destination.

## Commands

Run `cfs help` or `cfs help export`. From an OS shell, prefix each command with `cfs`. For an interactive session run `cfs` alone. Use Up and Down for session history, Left and Right for editing, and Tab for command and selection completion.

```text
games list
use game "Run Bun!"
sets list
use set Utility
sets info
export --format png --row 1 --face both --out preview
export --format csv --out table
exit
```

Save these lines as UTF-8 for `cfs batch playtest.txt` or pipe them to `cfs`. Each nonblank line is one command. Lines beginning with # are comments. Single or double quotes group words. Shell expansion and command substitution are unavailable inside cfs. Failed direct commands and batches return 1. Batches stop at the first error and retain prior output.

- `games list` and `sets list [--game GAME]` show aligned names and UUIDs in the terminal and tab-separated fields for scripts. GAME also accepts an absolute path to the UUID directory containing Info.ini.
- `sets info [--game GAME] [--set SET]` prints the game, set, row count and dimensions. Names are matched case-insensitively for ASCII. Use UUIDs for ambiguous names.
- `use game GAME` clears the selected set. `use set SET` selects one in the active game. Explicit command options override session selections for that command.
- `export [--game GAME] [--set SET] --format png|csv [--out PATH] [--row N] [--face front|back|both]` uses Studio's saved settings. Rows start at 1. Omit the row for all cards. An explicit PNG face setting uses individual backs. Missing output folders are created. Existing files are never overwritten. A failed export may leave a directory behind.
- `pwd`, `cd PATH` and `ls [PATH]` work after selecting a game in a shell or batch. Use `cd ..` to move up one level within the game.
- `history`, `clear`, `help [COMMAND]`, `version` and `exit` are also available.

Export loads a temporary copy of the selected set plus shared scripts, fonts, symbols and root files. Allow sufficient temporary space. Save changes before exporting. Only use trusted projects. Copying isolates normal Studio file updates but cannot restrict arbitrary game scripts or provide resources stored in other sets.

## Verification

From dev/CLI run `lua Tests/CLI.lua` with Lua 5.4 for simulated input and command tests. For integration, use a temporary copy of Run Bun with its saved export paths pointed to scratch folders. Select that copy by its absolute UUID folder before running the examples. Check the two PNGs and CSV against the saved Utility cards. Repeating the batch should fail on the existing output. Dox includes CFS.CLI when Studio source is enabled in the game's documentation settings.