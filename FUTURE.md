# Future work

## Automatic updates

Add a patcher that checks for the latest Card Forge Studio version on startup and automatically patches the application. The implementation approach remains to be decided.

## Downloadable and updatable examples

Add a menu entry for downloading example games, starting with Run Bun. Download Run Bun from its repository when the user does not already have it, and offer updates for an existing copy.

The patcher must also support updates for examples, including Run Bun. Example updates are optional: users choose whether to apply them and can decline updates to keep their own edited copy. Card Forge Studio itself updates automatically on startup.

## Optional log subentries

Implemented in the log class and log window on 2026-11-17. Note, Warning, Error and Debug return entry handles and accept an optional parent handle. The viewer has expandable branches and copies descendants with their parent. Source reviewed; runtime and visual verification remain with the user. Converting manual-export progress messages to use parent handles remains pending.

Allow each Studio log entry to have optional subentries. For example, a manual export should create one top-level entry, with steps such as reading the manual, paginating, and writing the PDF recorded beneath it. Each step should be visible without increasing the top-level entry count.

A tree view in the log window could let users expand an entry to inspect its steps or collapse it to see the main operations. Ordinary messages can remain standalone entries.
