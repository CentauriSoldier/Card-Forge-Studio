# Find the card scripts

Choose **Card Set > Edit Source...**. The set's source includes Draw.lua for the front, DrawBack.lua for the back, and RowProc.lua for processing ordinary cell values. Keep these roles separate as you learn: first enter data, then process it if needed, then draw the result.

Save source changes in the source editor. Saving Base Data does not save an unsaved script editor buffer. Use **Card Set > Browse** when you need to inspect the actual set files.

When a design builds its image path from the card name, **card names must match the primary image's filename without its extension**. For example, a draw script using `"Images/".._tRow.Name..".png"` needs Scout.png for a card named Scout. This is the naming convention used by that script. A design using a separate Artwork column instead follows that column's path. The starter drawing script does neither until you add the instructions.

![The Card Set Source Editor has separate Draw.lua, DrawBack.lua, and RowProc.lua tabs. Run Bun! already has drawing code; a newly created set starts with an empty drawing callback.](/DrawingSource.png)
