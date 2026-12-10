# Choose one value or several

A DROPDOWN holds one configured choice. Add the actual labels you want to store, including their intended capitalization. Selecting the blank entry clears the cell.

Use MULTISELECT when several choices may apply, such as Flying and Fast. Configure those choices in Columns, save the settings, then open the cell editor. Check the desired entries and choose **Apply**. **Cancel** leaves the cell unchanged; **Clear** removes its selection.

Multiple selections are stored as a Lua list of strings, such as {"Flying","Fast"}. Selecting nothing stores an empty cell. That representation matters to a script reading the field: it is not a comma-separated sentence or automatically a Lua table in an ordinary row.

If you remove a configured choice already used by cards, review those cells. Changing the allowed list does not silently rewrite their data.
