# Decide what blank means

Decide what an empty field means for each column. An empty optional subtitle can mean “draw no subtitle.” An empty required cost may indicate an unfinished card. Neither automatically means the number zero.

The grid stores cell values as text. A calculation must convert the relevant text to a number and decide what to do when conversion fails. The row-processor example deliberately rejects a missing or invalid Cost so the problem is visible.

Typed columns provide controls and validation for specific kinds of values. Their **Error on empty** setting flags blanks for applicable custom types; it does not invent a default value. Use the typed-column lesson before introducing dropdowns, switches, colors, or lists, because their stored representations affect scripts that read them.
