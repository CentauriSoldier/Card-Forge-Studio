# Start with pass-through

RowProc.lua returns the function Card Forge Studio calls for ordinary cells. It receives the source row and column numbers, the header, a read-only view of the source row, the current source text, and a function for looking up an already processed value.

Start from the pass-through behavior: return sText unchanged. That preserves entered values and gives you a working baseline. The Name column is passed through separately, and CODE columns use their own execution path.

Make this exercise in the practice set with Cost and DisplayCost columns already present. Save its data first. You will replace only DisplayCost's result, leaving all other ordinary fields alone. This narrow condition prevents the calculation from accidentally replacing names, descriptions, and other unrelated cells.

![Run Bun! currently uses this pass-through RowProc.lua. Its returned function receives the six processing arguments and returns sText unchanged.](/RowProcessor.png)
