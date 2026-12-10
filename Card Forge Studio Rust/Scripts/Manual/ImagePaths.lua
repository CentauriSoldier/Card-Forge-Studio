--[[!
@fqxn CFS.Manual.ImagePaths
@desc Resolves the manual's image shorthand through existing FS APIs. Never evaluates source expressions or changes the active game.
!]]
local wx = require("wx");
local ImagePaths = {};

local function encode(sText)
    return (sText:gsub("([^A-Za-z0-9_./~-])", function(sChar) return string.format("%%%02X", sChar:byte()); end));
end

function ImagePaths.catalog(tContext)
    local pGame = tContext.gameRoot:gsub("\\", "/"):gsub("/+$", "");
    local sGame = assert(pGame:match("([^/]+)$"), "Missing manual game root.");
    local pRoot = assert(FS.Game.GetRoot(sGame), "Cannot resolve the manual's game through FS."):gsub("\\", "/"):gsub("/+$", "");
    assert(pRoot:lower() == pGame:lower(), "The manual game root does not match FS.");
    local tCatalog = {game = {path = pRoot, key = "game"}, sets = {}};
    for _, sUUID in ipairs(FS.Game.GetCardSetUUIDs(sGame) or {}) do
        local pSet = assert(FS.CardSet.GetRoot(sGame, sUUID), "Cannot resolve card set through FS.");
        local sName = INIFile.GetValue(FS.CardSet.GetInfoINIPath(sGame, sUUID), "SETTINGS", "Name");
        assert(type(sName) == "string" and sName:match("%S"), "Card set has no name.");
        if (tCatalog.sets[sName] ~= nil) then tCatalog.sets[sName] = false;
        else tCatalog.sets[sName] = {path = pSet:gsub("\\", "/"), key = "set-"..sUUID:lower()}; end
    end
    return tCatalog;
end

function ImagePaths.parse(sValue)
    sValue = sValue:match("^%s*(.-)%s*$"):gsub("^<(.*)>$", "%1");
    if (not sValue:match("^PATH_")) then return nil; end
    local sName, sRelative;
    sRelative = sValue:match('^PATH_GAME%s*%(%s*%)%s*%+%s*"([^"\r\n]+)"$');
    if (not sRelative) then sName, sRelative = sValue:match('^PATH_CARDSET%s*%(%s*"([^"\r\n]+)"%s*%)%s*%+%s*"([^"\r\n]+)"$'); end
    assert(sRelative, 'Use PATH_GAME() + "/Images/file.png" or PATH_CARDSET("Name") + "/Images/file.png".');
    sRelative = sRelative:gsub("^/", "");
    assert(sRelative ~= "" and not sRelative:find('[%z\1-\31\\:?#%%]') and not sRelative:match("^/"), "Invalid relative image path.");
    for sPart in sRelative:gmatch("[^/]+") do assert(sPart ~= "." and sPart ~= "..", "Image paths cannot traverse folders."); end
    assert(not sRelative:find("//", 1, true), "Empty image path component.");
    return {name = sName, relative = sRelative};
end

function ImagePaths.resolve(tContext, sValue)
    local tReference = ImagePaths.parse(sValue);
    if (not tReference) then return nil; end
    tContext.imageCatalog = tContext.imageCatalog or ImagePaths.catalog(tContext);
    local tRoot = tContext.imageCatalog.game;
    if (tReference.name) then tRoot = tContext.imageCatalog.sets[tReference.name]; end
    assert(tRoot ~= false, "More than one card set is named "..tostring(tReference.name)..".");
    assert(tRoot, "Unknown card set: "..tostring(tReference.name));
    local pImage = tRoot.path.."/"..tReference.relative;
    assert(wx.wxFileExists(pImage), "Missing referenced image: "..pImage);
    local sTarget = "referenced-images/"..tRoot.key.."/"..tReference.relative;
    tContext.imageFiles = tContext.imageFiles or {};
    tContext.imageFiles[sTarget] = pImage;
    return encode(sTarget);
end

function ImagePaths.source(tContext, sURL)
    local sTarget = sURL:gsub("%%(%x%x)", function(sHex) return string.char(tonumber(sHex, 16)); end);
    return tContext.imageFiles and tContext.imageFiles[sTarget];
end

return ImagePaths;
