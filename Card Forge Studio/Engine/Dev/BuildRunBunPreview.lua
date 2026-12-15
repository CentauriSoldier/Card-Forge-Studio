-- Run from Engine with Studio Lua. Arguments: Studio export root, optional fresh library.
-- Each set subfolder contains both faces exported in Cards.lua design order.
-- Supply an absolute script path so Windows can resolve the native LuaEx modules.
local pRoot = assert(arg[0]:gsub("\\", "/"):match("^(.+)/Dev/BuildRunBunPreview.lua$"),
    "Pass the absolute path of Dev/BuildRunBunPreview.lua.");
package.path = pRoot.."/?.lua;"..pRoot.."/../Scripts/Plugins/?.lua;"..package.path;
require("LuaEx.init");
package.path = package.path..";../Scripts/?.lua";
local Writer = require("CFA.Writer");
local Reader = require("CFA.Reader");
local Cards = dofile("Examples/Source/Run Bun Preview/Cards.lua");
local pInput = assert(arg[1]);
local pLibrary = arg[2] or "Examples/Games";
local pOutput = pLibrary.."/"..Cards.Title;
local pStage = pLibrary.."/.preview-"..string.uuid();
assert(not io.isdir(pOutput), "Use an empty destination.");
assert(io.mkdir(pStage) and io.mkdir(pStage.."/CardSets"));

local function pack(sKind, sUUID, sTitle, tFiles)
    local pFile = pStage..(sKind == "set" and "/CardSets/" or "/")..sUUID..".cfa";
    assert(Writer.write(pFile, {Kind = sKind, UUID = sUUID, Title = sTitle}, tFiles));
    local hReader = assert(Reader.open(pFile));
    local bOK, sError = pcall(function()
        for _, tFile in ipairs(tFiles) do
            assert(hReader.read(tFile.Path) == tFile.Bytes, tFile.Path);
        end
    end);
    hReader.close();
    assert(bOK, sError);
    print(sTitle, #tFiles);
end

for _, tSet in ipairs(Cards.Sets) do
    local tFiles = {{Path = "Manifest.txt", Bytes = tSet.Manifest}};
    local tSeen = {};
    for nIndex, tRow in ipairs(tSet.Designs) do
        local tCard = Cards.ByKey[tRow[1]];
        for _, sFace in ipairs({"Front", "Back"}) do
            local pPath = tCard[sFace];
            local pPNG = string.format("%s/%s/%04d_%s_%s.png", pInput, tSet.Name, nIndex, tCard.Name, sFace:lower());
            local hFile <close> = assert(io.open(pPNG, "rb"));
            if (not tSeen[pPath]) then
                local sBytes = assert(hFile:read("a"));
                local nWidth, nHeight = string.unpack(">I4I4", sBytes, 17);
                assert(nWidth == 825 and nHeight == 1125, pPNG);
                table.insert(tFiles, {Path = pPath, Bytes = sBytes});
                tSeen[pPath] = true;
            end
        end
    end
    pack("set", tSet.UUID, tSet.Name, tFiles);
end
pack("game", Cards.UUID, Cards.Title, {{Path = "Manifest.txt", Bytes = Cards.Manifest}});
assert(os.rename(pStage, pOutput));
