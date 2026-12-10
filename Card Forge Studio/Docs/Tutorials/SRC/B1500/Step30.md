# Distinguish empty from off

TOGGLE and CHECKLIST each represent two configured values. The defaults are the text false for Off and true for On. You may choose other distinct, nonempty strings in Columns if your scripts expect them.

A blank cell is a third condition: no value has been entered. Its control appears ghosted, and a left click does not turn that absence into a value. **Right-click the blank cell to restore the configured Off value.** Once populated, left-click to switch between Off and On.

Right-click a populated control to clear it again. This lets you distinguish an unanswered field from an intentional Off setting.

Practice the full cycle on one row and inspect the stored text. In Lua, the string "false" is not the boolean false; compare the stored value deliberately instead of using its truthiness as a boolean test.
