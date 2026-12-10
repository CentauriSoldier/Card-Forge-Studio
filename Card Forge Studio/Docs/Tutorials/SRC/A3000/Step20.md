# Return a function

Enter this complete example in Scout's Greeting code cell, then save the cell through its editor.

~~~lua
return function()
    return "Hello, "..tostring(_tRow.Name);
end
~~~

There are two returns with different jobs. The outer chunk returns a function to Card Forge Studio. Card Forge Studio then calls that function during row processing, and the inner return supplies this cell's result.

For a successful cell, Final Data displays **COMPILED**, not the greeting itself. The first returned value is retained for the renderer, where `_tRow.Greeting` can be used by the drawing script. This marker tells you compilation and execution succeeded; it is not the value you should try to draw as the greeting.

Keep this example simple until the complete path from code cell to drawing is clear.

![Florian's existing Description returns a function, which returns a table containing rules text. The Greeting exercise returns a string instead; both keep the required outer function.](/CodeCell.png)
