--[[!
@fqxn CFS.Architect.Storage
@desc Reads data-only Lua records through Studio's CFA parser. Uses the shared editor transaction for checked file replacement.
!]]
local Index = require("CFA.Index");
local Storage = {};

--[[!
@fqxn CFS.Architect.Storage.decode
@desc Accepts a single returned table with named fields and arrays of records. Never evaluates the game file.
!]]
function Storage.decode(sSource)
    local sBody = sSource:gsub("^\239\187\191", ""):match("^%s*return%s*({.*})%s*;?%s*$");
    assert(sBody, "Architect.lua must return a single data table.");
    local tData, sError = Index.decode(sBody);
    assert(tData, "Invalid Architect.lua: "..tostring(sError));
    assert(tData.Version == 1, "Unknown Architect file version.");
    return tData;
end

--[[!
@fqxn CFS.Architect.Storage.escape
@desc Encodes only the special bytes permitted by the CFA string reader.
!]]
local function escape(sByte)
    if (sByte == '"' or sByte == "\\") then return "\\"..sByte; end
    return ("\\%03d"):format(sByte:byte());
end

--[[!
@fqxn CFS.Architect.Storage.record
@desc Writes a record deterministically. Short leaf records stay together and arrays retain their order.
!]]
local function record(tData, sIndent)
    local tKeys, tFields = {}, {};
    local bNested = false;
    for sKey, vValue in pairs(tData) do
        tKeys[#tKeys + 1] = sKey;
        if (type(vValue) == "table") then bNested = true; end
    end
    table.sort(tKeys);
    local sPad = sIndent.."    ";
    for _, sKey in ipairs(tKeys) do
        local vValue = tData[sKey];
        local sValue;
        if (type(vValue) == "table") then
            local tRows = {};
            for i, tRow in ipairs(vValue) do
                tRows[i] = sPad.."    "..record(tRow, sPad.."    ")..",";
            end
            sValue = #tRows == 0 and "{}" or "{\n"..table.concat(tRows, "\n").."\n"..sPad.."}";
        elseif (type(vValue) == "string") then
            sValue = '"'..vValue:gsub('[%z\1-\31\127"\\]', escape)..'"';
        else
            assert(math.tointeger(vValue) and vValue >= 0, "Expected an unsigned whole number.");
            sValue = tostring(math.tointeger(vValue));
        end
        tFields[#tFields + 1] = sKey.." = "..sValue;
    end
    if (not bNested) then return "{ "..table.concat(tFields, ", ").." }"; end
    return "{\n"..sPad..table.concat(tFields, ",\n"..sPad)..",\n"..sIndent.."}";
end

--[[!
@fqxn CFS.Architect.Storage.encode
@desc Produces editable Lua text for the current game.
!]]
function Storage.encode(tData)
    return "return "..record(tData, "").."\n";
end

--[[!
@fqxn CFS.Architect.Storage.open
@desc Captures the original file bytes for conflict detection.
!]]
function Storage.open(pFile)
    local tModel = require("Windows.Editors.Common").model({
        {path = pFile, name = FILESPEC_GAME_ARCHITECT.Full, kind = "lua"},
    });
    local tFile = tModel.files[1];

    --[[!
    @fqxn CFS.Architect.Storage.save
    @desc Checks parser limits and the complete round trip before staging a replacement.
    !]]
    local function save(sBytes)
        assert(Storage.encode(Storage.decode(sBytes)) == sBytes, "Architect data failed round-trip validation.");
        tFile.text = sBytes;
        tModel.save();
    end

    return Storage.decode(tFile.original), save;
end

return Storage;
