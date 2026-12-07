# Return a helper table

Through Game > Browse, create Scripts/Labels.lua in the game's resource folder with this content:

~~~lua
local tLabels = {};

function tLabels.cost(nCost)
    assert(type(nCost) == "number", "A numeric cost is required.");
    return "Cost: "..tostring(nCost);
end

return tLabels;
~~~

The module creates a table, attaches one function, and returns the table. Loading it supplies the helper; it does not draw a card or choose a row.

The function expects a number. A caller reading ordinary CSV text should convert and validate that text before calling it. Keeping that contract explicit avoids a helper that silently accepts malformed values and produces convincing but incorrect labels.
