# Review data and galleries

Data exporters use a snapshot of final processed values for the requested rows. CSV retains the header-based table. JSON and Lua include ordered columns and per-card values; inspect that structure before writing an importer that assumes a different shape.

Ordinary final values are exported as text. A CODE column's grid status is not a general serialization of an arbitrary Lua object returned by that cell. Do not use a data export as a replacement for preserving executable source.

For HTML output, review the generated gallery and its associated files together. Keep the complete output when moving it. Check a long name, an unusual character, and more than one card so the review covers actual content as well as the first picture.
