-- Initialize only application-independent framework classes and game services.
require("CoG.load")();
FTCSV = require("FTCSV.ftcsv");
CSV_DELIMITER = ",";
PROCSYS_TO_TABLE, PROCSYS_TO_NUMBER = 1, 2;
SANDBOX_TIME_START = os.time();
FS = {GetResourceRoot = function() return Native.ResourceRoot; end};
CFS = {Log = {Debug = Native.Log, Note = Native.Log, Warning = Native.Log,
    Error = Native.Log, ClearWindow = Native.ClearLog}};
local ImportSystem = require("Globals.ImportSystem");
Import = ImportSystem.Import;

-- Style records are retained for the native style renderer, not converted or saved.
local tStyles = {};
if (Native.ResourceExists("Styles.ini")) then
    local oStyles = Ini(Native.ReadResource("Styles.ini"));
    for _, sName in ipairs(oStyles.GetSectionNames()) do
        local tStyle = {};
        for _, sKey in ipairs(oStyles.GetValueNames(sName)) do
            tStyle[sKey] = oStyles.GetValue(sName, sKey, true);
        end
        local sCanonical = sName:upper();
        tStyle.GetName = function() return sCanonical; end;
        -- Preserve FontStyle's callable markup wrapper used by existing code cells.
        setmetatable(tStyle, {
            __call = function(_, sText) return '<'..sCanonical..'>'..sText..'</'..sCanonical..'>'; end,
        });
        tStyles[sCanonical] = tStyle;
    end
end
STYLE = setmetatable({}, {
    __index = function(_, sName) return rawtype(sName) == "string" and tStyles[sName:upper()] or nil; end,
    __newindex = function() error("Cannot modify read-only STYLE.", 2); end,
});
local tActiveRow;
Forge.SetActiveRow = function(tRow) tActiveRow = tRow; end;
Forge.GetActiveRow = function() return tActiveRow; end;
UserEnv = require("Globals.UserEnv");
return require("Application.Session");
