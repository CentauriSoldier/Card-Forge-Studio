-- Studio's UI entry point owns the window and single-instance lock.
-- Use a private application directory for processing saved, trusted game scripts.
local Export = {};
local wx, pGames, pScratch, oLog;

function Export.open(tSession)
    if (wx) then return wx; end
    local pRoot = tSession.root;
    package.cpath = pRoot.."/Bin/"..tSession.platform..(tSession.platform == "WIN" and "/?.dll" or "/?.so")..";";
    package.path = pRoot.."/Scripts/?.lua;"..pRoot.."/Scripts/?/init.lua";
    local oWX = require("wx");
    oWX.wxGetApp():SetAppName("Card Forge Studio");
    pGames = oWX.wxStandardPaths.Get():GetUserLocalDataDir():gsub("\\", "/").."/Games";
    oLog = oWX.wxLogNull();
    wx = oWX;
    return wx;
end

local function removeCopy(pPath)
    assert(pScratch and (pPath == pScratch or pPath:sub(1, #pScratch + 1) == pScratch.."/"));
    for _, sName in ipairs(Export.names(pPath, wx.wxDIR_FILES + wx.wxDIR_HIDDEN)) do
        assert(wx.wxRemoveFile(pPath.."/"..sName), sName);
    end
    for _, sName in ipairs(Export.names(pPath, wx.wxDIR_DIRS + wx.wxDIR_HIDDEN)) do
        assert(sName ~= "." and sName ~= "..");
        removeCopy(pPath.."/"..sName);
    end
    assert(wx.wxRmdir(pPath), pPath);
end

local function initialize(tSession)
    Export.open(tSession);
    if (tSession.ready) then return; end
    assert(not pScratch, "Initialization failed. Restart cfs.");
    local oFile = wx.wxFile();
    local pMarker = wx.wxFileName.CreateTempFileName("cfs-cli-", oFile);
    oFile:Close();
    assert(pMarker and pMarker ~= "", "Cannot allocate temporary storage.");
    local pTemp = pMarker:gsub("\\", "/")..".dir";
    local bCreated = wx.wxMkdir(pTemp);
    wx.wxRemoveFile(pMarker);
    assert(bCreated, "Cannot create private application directory.");
    pScratch = pTemp;
    tSession.cleanup = function()
        if (ProcSys) then ProcSys.Shutdown(); end
        removeCopy(pTemp);
    end
    assert(wx.wxMkdir(pScratch.."/Games"));
    local tConstants = {
        APP_NAME = "Card Forge Studio", APP_CFG = "Card Forge Studio.cfg", APP_PATH = tSession.root,
        APP_MAJOR_VERSION = "v0.", APP_BUILD_VERSION = ".alpha", _AppDataLocal = pScratch,
        APP_GITHUB = "https://github.com/CentauriSoldier/Card-Forge-Studio",
        APP_WEBSITE = "https://www.cardforge.studio/", APP_PATREON = "https://www.patreon.com/CentauriSoldier",
    };
    setmetatable(_G, {
        __index = function(_, sKey) return tConstants[sKey]; end,
        __newindex = function(tGlobal, sKey, vValue)
            assert(tConstants[sKey] == nil, "Protected launcher constant.");
            rawset(tGlobal, sKey, vValue);
        end,
    });
    require("Globals");
    tSession.ready = true;
end

function Export.names(pPath, nFlags)
    local oDir = wx.wxDir(pPath);
    assert(oDir:IsOpened(), "Cannot open "..pPath);
    local tNames = {};
    local bFound, sName = oDir:GetFirst("", nFlags);
    while bFound do
        tNames[#tNames + 1] = sName;
        bFound, sName = oDir:GetNext();
    end
    oDir:delete();
    table.sort(tNames);
    return tNames;
end

-- A linked game root is valid. Resolve both paths before comparing components.
local function inside(pRoot, pPath)
    local sRoot = canonicalPath(pRoot);
    local sPath = canonicalPath(pPath);
    if (not sRoot or not sPath) then error("Cannot resolve "..pPath, 0); end
    local sPrefix = sRoot:gsub("/+$", "").."/";
    if (sRoot ~= sPath and sPath:sub(1, #sPrefix) ~= sPrefix) then
        error("Path leaves the selected root: "..pPath, 0);
    end
    return sPath;
end

local function relative(pFolder, pInput)
    pInput = pInput:gsub("\\", "/");
    if (pInput:sub(1, 1) == "/" or pInput:find("[:%z\r\n]")) then
        error("Use a relative path inside the selected folder.", 0);
    end
    local tParts = {};
    for sPart in (pFolder.."/"..pInput):gmatch("[^/]+") do
        if (sPart == "..") then
            if (#tParts == 0) then error("Path leaves the selected root.", 0); end
            tParts[#tParts] = nil;
        elseif (sPart ~= ".") then
            tParts[#tParts + 1] = sPart;
        end
    end
    return table.concat(tParts, "/");
end

function Export.folder(tSession, pInput)
    local pRoot = tSession.game.path;
    local pFolder = relative(tSession.folder, pInput);
    local pPath = pRoot;
    for sPart in pFolder:gmatch("[^/]+") do
        pPath = pPath.."/"..sPart;
        inside(pRoot, pPath);
    end
    if (not wx.wxDirExists(pPath)) then error("Not a directory: "..pPath, 0); end
    return pPath, pFolder;
end

function Export.gamePath(tSession, pPath)
    initialize(tSession);
    pPath = pPath:gsub("\\", "/"):gsub("/+$", "");
    local sID = pPath:match("([^/]+)$");
    assert(wx.wxIsAbsolutePath(pPath) and sID and #sID == 36 and sID:match("^%x+%-%x+%-%x+%-%x+%-%x+$")
        and wx.wxFileExists(pPath.."/Info.ini"), "Expected absolute game UUID directory.");
    inside(pPath, pPath.."/Info.ini");
    return {name = INIFile.GetValue(pPath.."/Info.ini", "SETTINGS", "Name"), id = sID, path = pPath};
end

function Export.list(tSession, tGame)
    initialize(tSession);
    local pPath = tGame and tGame.path.."/CardSets" or pGames;
    local tList = {};
    assert(wx.wxDirExists(pPath), "Cannot access "..pPath..". Specify an absolute game UUID directory with --game.");
    if (tGame) then inside(tGame.path, pPath); end
    for _, sID in ipairs(Export.names(pPath, wx.wxDIR_DIRS)) do
        local pFolder = pPath.."/"..sID;
        if (#sID == 36 and sID:match("^%x+%-%x+%-%x+%-%x+%-%x+$") and wx.wxFileExists(pFolder.."/Info.ini")) then
            if (tGame) then inside(tGame.path, pFolder); end
            inside(tGame and tGame.path or pFolder, pFolder.."/Info.ini");
            local sName = INIFile.GetValue(pFolder.."/Info.ini", "SETTINGS", "Name");
            tList[#tList + 1] = {name = sName or sID, id = sID, path = pFolder};
        end
    end
    table.sort(tList, function(a, b) return a.name:lower() < b.name:lower(); end);
    return tList;
end

function Export.readRows(tGame, tSet)
    local pFile = tSet.path.."/Data.csv";
    inside(tGame.path, pFile);
    return ProcSys.ReadBaseData(pFile);
end

local function copy(pFrom, pTo)
    assert(wx.wxCopyFile(pFrom, pTo, false), "Cannot copy "..pFrom);
end

local function copyTree(pFrom, pTo, pRoot, tParents)
    local sKey = inside(pRoot, pFrom);
    if (tParents[sKey]) then error("Circular directory link: "..pFrom, 0); end
    tParents[sKey] = true;
    assert(wx.wxMkdir(pTo), "Cannot create "..pTo);
    for _, sName in ipairs(Export.names(pFrom, wx.wxDIR_FILES)) do
        inside(pRoot, pFrom.."/"..sName);
        copy(pFrom.."/"..sName, pTo.."/"..sName);
    end
    for _, sName in ipairs(Export.names(pFrom, wx.wxDIR_DIRS)) do
        copyTree(pFrom.."/"..sName, pTo.."/"..sName, pRoot, tParents);
    end
    tParents[sKey] = nil;
end

-- Match the editor's per-format destination without saving CLI overrides.
local function destination(tGame, pSaved, pOut)
    pOut = (pOut or ""):gsub("\\", "/");
    if (wx.wxIsAbsolutePath(pOut)) then
        if (package.config:sub(1, 1) == "\\" and not (pOut:match("^%a:/") or pOut:match("^//[^/]+/[^/]+"))) then
            error("Specify a full drive or network path.", 0);
        end
        local tMissing, pParent = {}, pOut;
        while not wx.wxDirExists(pParent) do
            tMissing[#tMissing + 1] = pParent;
            pParent = pParent:gsub("/+$", ""):match("^(.*/)[^/]+$");
            if (not pParent or wx.wxFileExists(tMissing[#tMissing])) then error("Cannot create "..pOut, 0); end
        end
        for i = #tMissing, 1, -1 do
            if (not wx.wxMkdir(tMissing[i])) then error("Cannot create "..tMissing[i], 0); end
        end
        return pOut;
    end

    local pChild = relative("", pOut);
    local pBase = (pSaved or ""):gsub("\\", "/");
    if (pBase == "" or not wx.wxIsAbsolutePath(pBase) or not wx.wxDirExists(pBase)) then
        pBase = tGame.path.."/Exports";
        if (not wx.wxDirExists(pBase) and not wx.wxMkdir(pBase)) then error("Cannot create "..pBase, 0); end
        inside(tGame.path, pBase);
    end
    local pPath = pBase;
    for sPart in pChild:gmatch("[^/]+") do
        pPath = pPath:gsub("/+$", "").."/"..sPart;
        if (not wx.wxDirExists(pPath) and not wx.wxMkdir(pPath)) then error("Cannot create "..pPath, 0); end
        inside(pBase, pPath);
    end
    return pPath;
end

function Export.run(tGame, tSet, tOptions)
    if (Export.active) then
        CFS.Game.Deactivate();
        ProcSys.Shutdown();
        removeCopy(Export.active);
        Export.active = nil;
    end
    local pGame = pScratch.."/Games/"..tGame.id;
    assert(wx.wxMkdir(pGame));
    Export.active = pGame;
    for _, sFile in ipairs(Export.names(tGame.path, wx.wxDIR_FILES)) do
        inside(tGame.path, tGame.path.."/"..sFile);
        copy(tGame.path.."/"..sFile, pGame.."/"..sFile);
    end
    for _, sName in ipairs({"Scripts", "Symbols", "Fonts"}) do
        if (wx.wxDirExists(tGame.path.."/"..sName)) then copyTree(tGame.path.."/"..sName, pGame.."/"..sName, tGame.path, {}); end
    end
    assert(wx.wxMkdir(pGame.."/CSV Backup"));
    assert(wx.wxMkdir(pGame.."/Docs"));
    assert(wx.wxMkdir(pGame.."/CardSets"));
    copyTree(tSet.path, pGame.."/CardSets/"..tSet.id, tGame.path, {});
    CFS.Game.Refresh();
    local oGame = assert(CFS.Game.GetAll()[1], "Cannot load private game copy.");
    CFS.Game.Activate(oGame);
    local oSet = assert(oGame.GetCardSet(tSet.id), "Cannot find set.");
    local tDataSession = require("Windows.DataSession").create();
    ProcSys.BindSession(tDataSession);
    local tData = ProcSys.LoadCardSet(oSet);
    local tSettings = require("Exporter").get(tOptions.format).load(FS.CardSet.Info);
    tSettings.type = tOptions.format;
    if (tOptions.face) then
        tSettings.sides = ({front = "fronts", back = "backs", both = "both"})[tOptions.face];
        tSettings.backs = "individual";
    end
    local tRows = {};
    if (tOptions.row) then
        assert(tData.final[tOptions.row], "Row out of range.");
        tRows[1] = tOptions.row;
    else
        for nRow = 1, #tData.final do tRows[nRow] = nRow; end
    end
    local pOut = destination(tGame, tSettings.directory, tOptions.out);
    local bOK, nCount = pcall(tDataSession.options.onExport, tRows, pOut, tSettings);
    if (not bOK) then
        local sCollision = tostring(nCount):match("(Export file already exists: [^\r\n]+)");
        error(sCollision or nCount, 0);
    end
    print(tostring(nCount)..(nCount == 1 and " file" or " files").." written to "..pOut);
end

return Export;