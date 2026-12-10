# Separate source and results

Enter 2 in Scout's Cost and 5 in Guardian's Cost. Leave DisplayCost blank for now and save. With a pass-through RowProc.lua, those blanks remain blank in Final Data.

The next lesson will generate DisplayCost from Cost. Once that processor is installed, Base Data still contains your source values while Final Data shows text such as **Cost: 2**. You do not need to type that same display string into every row.

This separation matters when values change. Changing the source Cost lets the processor generate the new label consistently. A drawing script can then read `_tRow.DisplayCost` without repeating the calculation. Do not edit exported final data and expect it to become new source data automatically.

![Final Data explicitly identifies itself as read-only. Make source edits in Base Data.](/ReadOnly.png)
