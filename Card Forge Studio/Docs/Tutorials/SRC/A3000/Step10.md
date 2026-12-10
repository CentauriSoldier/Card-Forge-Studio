# Choose the right tool

Use a CODE column when a cell needs to supply Lua behavior or a value calculated by its own function. Use an ordinary column and RowProc.lua for a calculation shared consistently across rows. A CODE column carries more responsibility because each nonempty cell can contain different code.

In a practice set, add a Greeting column and assign it the CODE type in Columns. Save the settings, then open a Greeting cell's code editor from Base Data.

The editable code is stored encoded in the underlying CSV. Use the code editor rather than typing the encoded storage representation into the grid. A blank CODE cell is allowed and has no function result; decide how your drawing code should handle that absence.

![Run Bun! uses CODE for Description. Select the intended column before reviewing or changing its type.](/CodeColumn.png)

![Florian has a nonempty encoded Description in Base Data. Open Edit Code to work with its Lua source instead of the storage text.](/EncodedCell.png)
