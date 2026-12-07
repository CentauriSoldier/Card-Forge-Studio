# Save settings and recover invalid values

For custom types, Error on empty highlights a missing value. It does not supply a default or make Clear unavailable. Review flagged cells before treating the set as finished.

An existing nonempty value that does not fit its type is marked invalid, and its custom editor is unavailable. Hover for the reason. The grid directs you to correct such data manually in Data.csv. Save or deliberately discard Card Forge Studio's pending data first, keep a backup, and close the set before editing its CSV externally so an old in-memory table cannot overwrite your correction. Reopen and check the corrected row.

In Columns, **Discard settings and close** discards type-setting drafts only. Column additions, renames, or deletions already made remain as pending Base Data changes. Save or reload those separately. Read that distinction before using Discard as though it undid every action in the window.

![Base Data actions, from left: New, Columns, Reprocess Row, Save, and Edit Code. Save is disabled here because there are no pending data edits.](/DataActions.png)
