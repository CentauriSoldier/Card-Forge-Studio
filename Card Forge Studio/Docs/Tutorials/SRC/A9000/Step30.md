# Check the kind of value

Check value types at boundaries. Ordinary CSV values begin as text, so a number-looking value still needs conversion for arithmetic. CODE cells can return other Lua types, including tables and functions.

An empty string, zero, false, and nil have different meanings. A blank toggle is not automatically its configured Off value, and an empty numeric field is not automatically zero. Read the typed-column lesson before relying on those representations.

Use a specific assertion when an example requires a value. “Cost must be a number” is easier to act on than an arithmetic error several calls later. Then test both a valid value and the invalid input you meant to reject.

![This real code cell returns a table, not a string. The consuming drawing code must handle that kind of value deliberately.](/CodeCell.png)
