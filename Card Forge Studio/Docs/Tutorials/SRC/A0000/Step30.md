# Know your workbench

The source editor is where you edit scripts; the Log is where you investigate errors; Base Data and Final Data let you inspect inputs and results. Keep these windows available while learning so each change has a place to be checked.

Use the existing Card Forge Studio APIs inside the appropriate callback. Forge drawing functions require an active render pass. Calling them at the top level of an imported module is too early: the module is being loaded, not drawing a card.

LuaEx conventions distinguish values through names such as sText, nCost, tRow, and fGetFinalValue. The examples use those names to make argument roles visible. Read the actual function signature before copying an example into a different callback; row processors and drawing callbacks receive different arguments.

![The drawing callback receives the render arguments and reads the active row. This real Run Bun! script also reads the set dimensions.](/DrawingSource.png)
