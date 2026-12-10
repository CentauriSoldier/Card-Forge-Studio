# Separate data from drawing

Compare the source and processed values before changing rendering code. If Cost is wrong in Base Data, correct the entered value. If Cost is right but DisplayCost is wrong in Final Data, inspect RowProc.lua and its assumptions.

If Final Data is correct, inspect the drawing callback. Confirm it reads the intended column and face, then check the style name, path, coordinates, and call order.

CODE cells need one more distinction: COMPILED is a status marker, while the actual first return value is supplied to rendering. ERROR points back to the code-cell execution path. Treating the marker as the value can send you toward the wrong part of the system.

![Start with the source value in Base Data. Aisling's Name and ordinary fields provide a concrete row to compare.](/AislingData.png)

![Then inspect the same row in Final Data before changing drawing code. These fields use pass-through processing in this existing set.](/FinalData.png)
