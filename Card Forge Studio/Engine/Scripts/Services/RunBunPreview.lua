local wx = require("wx");
local Reader = require("CFA.Reader");
local Discovery = require("Scripts.Services.GameDiscovery");
local Preview = {};

-- Execute only installed source. Even a correctly signed archive supplies data only.
local function source(pRoot, sName)
    return assert(loadfile(pRoot.."/Examples/Source/Run Bun Preview/"..sName..".lua", "t"))();
end

function Preview.find(pRoot)
    local Cards = source(pRoot, "Cards");
    local tGames, tIssues = Discovery.scan(pRoot.."/Examples/Games");
    for _, tGame in ipairs(tGames) do
        if (tGame.Title == Cards.Title and tGame.UUID == Cards.UUID) then
            for _, tIssue in ipairs(tIssues) do
                if (tIssue.Path:sub(1, #tGame.Directory) == tGame.Directory) then
                    error(tIssue.Message);
                end
            end
            return tGame;
        end
    end
    error("Run Bun Preview game archive missing or ambiguous.");
end

local function readPackage(tRecord, sKind, sName, sManifest, fRead)
    local hReader = assert(Reader.open(tRecord.Archive));
    local bOK, sError = pcall(function()
        local tMeta = hReader.getMetadata();
        assert(tMeta.UUID == tRecord.UUID and tMeta.Kind == sKind and tMeta.Title == sName,
            "Unexpected package identity.");
        assert(hReader.read("Manifest.txt") == sManifest, "Incompatible card definitions.");
        if (fRead) then fRead(hReader); end
    end);
    hReader.close();
    if (not bOK) then error(sName.." / "..tostring(sError)); end
end

function Preview.load(pRoot)
    local tGame = Preview.find(pRoot);
    local Cards = source(pRoot, "Cards");
    readPackage(tGame, "game", Cards.Title, Cards.Manifest);
    local tImages, tSets = {}, {};
    for _, tSet in ipairs(tGame.Sets) do tSets[tSet.UUID] = tSet; end
    local function dispose()
        for sPath, oImage in pairs(tImages) do
            oImage:delete();
            tImages[sPath] = nil;
        end
    end
    local bOK, sError = pcall(function()
        for _, tSet in ipairs(Cards.Sets) do
            local tRecord = assert(tSets[tSet.UUID], "Missing set: "..tSet.Name);
            readPackage(tRecord, "set", tSet.Name, tSet.Manifest, function(hReader)
                for _, tRow in ipairs(tSet.Designs) do
                    local tCard = Cards.ByKey[tRow[1]];
                    for _, pPath in ipairs({tCard.Front, tCard.Back}) do
                        if (not tImages[pPath]) then
                            local sBytes = assert(hReader.read(pPath));
                            assert(sBytes:sub(1, 16) == "\137PNG\r\n\26\n\0\0\0\13IHDR", pPath);
                            local nWidth, nHeight = string.unpack(">I4I4", sBytes, 17);
                            assert(nWidth == 825 and nHeight == 1125, pPath);
                            local oStream = wx.wxMemoryInputStream(sBytes, #sBytes);
                            local bDecoded, oImage = pcall(function()
                                return wx.wxImage(oStream, wx.wxBITMAP_TYPE_PNG);
                            end);
                            oStream:delete();
                            assert(bDecoded and oImage:IsOk(), pPath);
                            tImages[pPath] = oImage;
                        end
                    end
                end
            end);
        end
    end);
    if (not bOK) then dispose(); error(sError); end
    return tImages, dispose;
end

function Preview.create(oParent, pRoot)
    local Cards, fGame, fPage = source(pRoot, "Cards"), source(pRoot, "Game"), source(pRoot, "Page");
    local tImages, dispose = Preview.load(pRoot);
    local bOK, tPage = pcall(fPage, oParent, function() return fGame(Cards); end, tImages, dispose);
    if (not bOK) then dispose(); error(tPage); end
    return tPage;
end
return Preview;
