# Follow one card

Begin with a saved practice set containing Scout and Guardian. Open Base Data and Final Data so you can follow one row through the system.

The base row holds the values you entered. Card Forge Studio processes ordinary columns through RowProc.lua and processes CODE columns through their own code-cell path. The resulting values become the row used for drawing.

Draw.lua receives the current front render pass; DrawBack.lua handles the back. During a draw pass, `_tRow` gives the active row's values, including code-column return values. A drawing call such as Forge.DrawText turns one of those values into visible marks.

This sequence helps locate mistakes. If the final value is already wrong, investigate processing. If the final value is right but the card is wrong, investigate how the drawing script uses it.

![Aisling in Base Data: the entered values are the starting point for processing and drawing.](/AislingData.png)

![The same source row in Final Data. Run Bun! uses pass-through processing for these ordinary fields, so their values agree.](/FinalData.png)
