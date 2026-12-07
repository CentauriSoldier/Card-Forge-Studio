# Import and check

Load the helper with Card Forge Studio's existing Import function:

~~~lua
local tLabels, sError = Import("Scripts/Labels.lua");
assert(tLabels, sError);
local sLabel = tLabels.cost(2);
assert(sLabel == "Cost: 2");
~~~

Import takes a complete resource-relative filename, including its extension. It does not add Scripts/ or .lua for you. Runtime failures return nil and an error, which the assertion reports. The returned table is assigned to tLabels, and the function call produces ordinary text. In a row processor you can return that text; in a drawing callback you can pass it to Forge.DrawText.

First test the fixed value 2. Then replace it with a validated value from your card data. If Import reports a missing module, check Scripts/Labels.lua and the active resource root. Do not fix the problem by embedding your computer's full path in every caller.
