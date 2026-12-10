# Calculate one field

Open RowProc.lua in the set's source editor and use the following function for the practice exercise. Save the script when ready.

~~~lua
return function(nRow, nColumn, sHeader, tRow, sText, fGetFinalValue)
    if sHeader == "DisplayCost" then
        local nCost = tonumber(tRow.Cost);
        assert(nCost, "Cost must be a number.");
        return "Cost: "..tostring(nCost);
    end
    return sText;
end
~~~

The header test limits the change to DisplayCost. The source row supplies Cost, tonumber converts its text, and assert stops processing if it cannot be read as a number. The final concatenation returns text such as **Cost: 2**.

An ordinary processed cell is replaced only by a string result. Returning a number directly does not store that number as the replacement text. Return sText for fields you are not changing so the function's intent stays clear.
