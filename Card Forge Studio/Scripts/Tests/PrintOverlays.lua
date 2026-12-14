-- Standalone native offscreen regression. No Studio windows or game files are opened.
local _pTests   = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])"));
local _pScripts = _pTests.."../";
package.path   = _pScripts.."?.lua;"..package.path;
package.cpath  = _pScripts.."../Bin/WIN/?.dll;"..package.cpath;
rawtype        = type;
require("Plugins.LuaEx.hook.iohook");
local wx       = require("wx");
local Catalog  = require("PrintOverlays");
CFS            = {FontStyle = {Get = function() end}};
FS             = {AppCFG = "test-only"};
INIFile        = {GetValue = function() return ""; end};
PROCSYS_LIVE_FILE_REPO_TIMER_INTERVAL = 1000;
local Forge    = require("Forge");

local function read(pFile)
    local oFile = assert(io.open(pFile, "rb"));
    local sData = oFile:read("a"); oFile:close(); return sData;
end

local function run()
    local tCategories, tErrors = Catalog.load();
    assert(#tErrors == 0, table.concat(tErrors, "\n"));
    local tProfiles = {};
    for _, tCategory in ipairs(tCategories) do
        if (tCategory.Name == "The Game Crafter") then
            for _, tProfile in ipairs(tCategory.Profiles) do tProfiles[tProfile.File] = tProfile; end
            assert(#tCategory.Profiles == 30);
        end
    end
    local tPoker = assert(tProfiles["PokerDeck.lua"]);
    assert(tPoker.Name == "Poker Deck" and tPoker.ID == "The Game Crafter/PokerDeck.lua");
    assert(Catalog.matches(tPoker, 825, 1125));
    assert(not Catalog.matches(tPoker, 1125, 825) and not Catalog.matches(tPoker, 900, 1500));
    assert(not pcall(Catalog.validate, {Name = "Invalid", DPI = 300, Image = {Width = 0, Height = 1}}));
    assert(tProfiles["TradingDeck.lua"].Trim[1][6] == 0);
    assert(tProfiles["CircleDeck.lua"].Trim[1][1] == "E");
    assert(tProfiles["HexDeck.lua"].Trim[1][1] == "M");
    assert(tProfiles["EuroPokerDeck.lua"].Trim[1][2] ~= tPoker.Trim[1][2]);

    local function render(tProfile, nWidth, nHeight, bOverlay, bGuide)
        local oBitmap = wx.wxBitmap(nWidth + 20, nHeight + 20, 32);
        local oDC = wx.wxMemoryDC(); oDC:SelectObject(oBitmap);
        oDC:SetBackground(wx.wxWHITE_BRUSH); oDC:Clear();
        if (bOverlay) then
            assert(Forge.DrawOverlay(oDC, tProfile, {x = 10, y = 10, width = nWidth, height = nHeight}, tProfile.Image.Width, tProfile.Image.Height));
        end
        if (bGuide) then
            oDC:SetPen(wx.wxBLACK_PEN); oDC:DrawLine(10, 12, nWidth + 10, 12);
        end
        oDC:SelectObject(wx.wxNullBitmap); oDC:delete();
        local oImage = oBitmap:ConvertToImage(); oBitmap:delete(); return oImage;
    end

    for _, tProfile in pairs(tProfiles) do
        for _, nScale in ipairs({0.25, 0.6}) do
            local nWidth = math.floor(tProfile.Image.Width * nScale);
            local nHeight = math.floor(tProfile.Image.Height * nScale);
            local oImage = render(tProfile, nWidth, nHeight, true, false);
            -- Outside the card stays white; bleed is tinted; the safe center stays clear.
            assert(oImage:GetRed(0, 0) == 255 and oImage:GetGreen(0, 0) == 255);
            assert(oImage:GetGreen(12, 12) < 255 and oImage:GetGreen(12, 12) > 0);
            assert(oImage:GetRed(10 + math.floor(nWidth / 2), 10 + math.floor(nHeight / 2)) == 255);
            assert(oImage:GetBlue(10 + math.floor(nWidth / 2), 10 + math.floor(nHeight / 2)) == 255);
            oImage:delete();
        end
    end
    local oGuide = render(tPoker, 330, 450, true, true);
    assert(oGuide:GetRed(100, 12) == 0 and oGuide:GetGreen(100, 12) == 0);
    oGuide:delete();
    local oOff = render(tPoker, 330, 450, false, false);
    assert(oOff:GetGreen(12, 12) == 255); oOff:delete();
    -- Mismatches must return before allocating or touching any drawing context.
    assert(Forge.DrawOverlay(nil, tPoker, {}, 900, 1500) == false);

    -- Exercise the real Forge front/back callbacks and PNG exporter using synthetic artwork.
    Forge.SetActiveCardSet({GetCardWidth = function() return 825; end, GetCardHeight = function() return 1125; end});
    Forge.SetActiveRow({Name = "Fixture"});
    Forge.SetDrawFunction(function() Forge.DrawRectangle(0, 0, 825, 1125, 0x4070A0FF); end);
    Forge.SetDrawBackFunction(function() Forge.DrawRectangle(0, 0, 825, 1125, 0xA07040FF); end);
    assert(Forge.OnTimer());
    local oCard, nRevision = Forge.GetBitmap();
    local oBefore = oCard:ConvertToImage(); local sPixels = oBefore:GetData(); oBefore:delete();
    local pBefore, pAfter = os.tmpname(), os.tmpname();
    local sFront;
    for _, sFace in ipairs({"front", "back"}) do
        Forge.SetFace(sFace); Forge.OnTimer();
        require("Exporters.ExporterPNG").render(sFace, pBefore, 40);
        local oPreview = render(tPoker, 330, 450, true, false); oPreview:delete();
        require("Exporters.ExporterPNG").render(sFace, pAfter, 40);
        local sBefore, sAfter = read(pBefore), read(pAfter);
        assert(sBefore == sAfter, "Overlay changed PNG bytes.");
        if (sFace == "front") then sFront = sBefore; else assert(sFront ~= sBefore, "Fixture faces must differ."); end
    end
    os.remove(pBefore); os.remove(pAfter);
    Forge.SetFace("front"); Forge.OnTimer();
    local oAfter = Forge.GetBitmap():ConvertToImage();
    assert(oAfter:GetData() == sPixels, "Overlay changed stored card pixels."); oAfter:delete();

    local sMain = read(_pScripts.."Windows/Main.lua");
    -- Exercise all ruler selections and check the exact bounds of a curved outline.
    FS.PrintProfileSamples = _pScripts.."../Images/Print Profile Samples";
    local Preview = require("Windows.PrintPreview");
    local tCache = {};
    local oFont = wx.wxFont(9, wx.wxFONTFAMILY_DEFAULT, wx.wxFONTSTYLE_NORMAL, wx.wxFONTWEIGHT_NORMAL);
    local nStartPaint = assert(sMain:find("if (bPrintOverlay and PrintOverlays.matches", 1, true));
    local nEndPaint = assert(sMain:find("\n        end", nStartPaint, true));
    local tPaint = {PrintOverlays = Catalog, Forge = Forge, tState = {}, require = require,
        dCanvas = {GetFont = function() return oFont; end}};
    local fPaint = assert(load(sMain:sub(nStartPaint, nEndPaint - 1), "Forge overlay paint", "t", tPaint));
    local tAxes = Catalog.measure(tPoker);
    assert(tAxes[1][2][2] - tAxes[1][2][1] == 750 and tAxes[2][2][2] - tAxes[2][2][1] == 1050);
    assert(tAxes[1][4][2] == 37.5 and tAxes[2][5][1] == 1087.5);
    local tCurve = {{"M", 0, 0}, {"C", 0, 100, 100, 100, 100, 0}, {"Z"}};
    local tTest = Catalog.measure({Image = {Width = 100, Height = 100}, Trim = tCurve, Safe = tCurve});
    assert(tTest[2][2][2] == 75);
    for _, tProfile in pairs(tProfiles) do
        for _, tAxis in ipairs(Catalog.measure(tProfile)) do
            local nSpan = 0;
            for nIndex = 3, 7 do nSpan = nSpan + tAxis[nIndex][2] - tAxis[nIndex][1]; end
            assert(math.abs(nSpan - tAxis[1][2]) < 0.00001);
        end
        tPaint.tPrintProfile = tProfile;
        tPaint.nCardWidth, tPaint.nCardHeight = tProfile.Image.Width, tProfile.Image.Height;
        local nScale = 760 / math.max(tPaint.nCardWidth, tPaint.nCardHeight);
        local nW, nH = math.floor(tPaint.nCardWidth * nScale), math.floor(tPaint.nCardHeight * nScale);
        tPaint.tView = {x = 5, y = 5, width = nW, height = nH};
        local oBitmap = wx.wxBitmap(nW + 10, nH + 10, 24);
        local function paint(bVisible, bMeasure, nOpacity)
            tPaint.bPrintOverlay = bVisible;
            tPaint.tState.printMeasurements, tPaint.tState.printOpacity = bMeasure, nOpacity;
            local oDC = wx.wxMemoryDC();
            tPaint.oDC = oDC;
            oDC:SelectObject(oBitmap);
            oDC:SetBackground(wx.wxWHITE_BRUSH);
            oDC:Clear();
            fPaint();
            oDC:SelectObject(wx.wxNullBitmap);
            oDC:delete();
            local oImage = oBitmap:ConvertToImage();
            local sData = oImage:GetData();
            oImage:delete();
            return sData;
        end
        local sBlank = paint(false, true, 100);
        local sColors = paint(true, false, 100);
        local sAll = paint(true, true, 100);
        assert(sColors ~= sBlank and sAll ~= sColors);
        local tSeen = {};
        for nMask = 0, 7 do
            tPaint.tState.printUnits = {Pixels = nMask & 1 ~= 0, Inches = nMask & 2 ~= 0, Millimeters = nMask & 4 ~= 0};
            local sResult = paint(true, true, 100);
            assert(not tSeen[sResult]);
            tSeen[sResult] = true;
            assert((nMask == 0) == (sResult == sColors) and (nMask == 7) == (sResult == sAll));
        end
        tPaint.tState.printUnits = nil;
        tSeen = {};
        for nMask = 0, 7 do
            tPaint.tState.printLayers = {Cut = nMask & 1 ~= 0, Bleed = nMask & 2 ~= 0, Safe = nMask & 4 ~= 0};
            local sResult = paint(true, false, 100);
            assert(not tSeen[sResult]);
            tSeen[sResult] = true;
            assert((nMask == 0) == (sResult == sBlank) and (nMask == 7) == (sResult == sColors));
            local sMeasured = paint(true, true, 100);
            assert((nMask == 0) == (sMeasured == sBlank) and (nMask == 7) == (sMeasured == sAll));
        end
        tPaint.tState.printLayers = nil;
        assert(paint(true, false, 100) == sColors and paint(true, true, 0) == sBlank);
        oBitmap:delete();
        for nRow = 0, 7 do
            local oPreview = Preview.render(tProfile, nRow > 0, nRow, oFont, tCache);
            assert(oPreview:IsOk() and tCache.file == FS.PrintProfileSamples.."/"..tProfile.ID:gsub("%.lua$", ".png"));
            oPreview:delete();
        end
        if (tProfile.File == "TokenSticker.lua") then
            assert(tCache.image:HasAlpha() and tCache.image:GetAlpha(0, 0) == 0);
        end
    end
    tCache.image:delete();
    print("PASS: 240 Forge unit combinations, 30 Forge measurement toggles, 240 sample previews, curve bounds and transparent coin.");

    -- Run Main's actual restore and shortcut handlers against independent set preferences.
    local tSaved = {
        one = {tPoker.ID, true, 37, true}, two = {"", false, 100, false},
        three = {"Missing/Removed.lua", true, 0}, four = {tProfiles["TarotDeck.lua"].ID, true, 50},
    };
    local tCurrent, fKey;
    local tEnvironment = setmetatable({
        PrintOverlays = Catalog, wx = wx, tState = {}, nCardWidth = 825, nCardHeight = 1125,
        tPrintCategories = tCategories, tPrintErrors = {}, bDataLoaded = true,
        FS = {CardSet = {GetPrintOverlay = function(_, sID) return table.unpack(tSaved[sID]); end}},
        ProcSys = {GetActiveCardSet = function() return tCurrent; end},
        CFS = {Keybinds = {Matches = function(sContext, sKey)
            return sContext == "Forge" and sKey == "PrintOverlay";
        end}},
        require = function(sName)
            assert(sName == "Windows.Options");
            return {togglePrintOverlay = function(sID) tSaved[sID][2] = not tSaved[sID][2]; end};
        end,
        protect = function(fHandler) return fHandler; end,
        dFrame = {Connect = function(_, _, fHandler) fKey = fHandler; end},
        fSetMainStatus = function() end,
        dCanvas = {Refresh = function() end},
    }, {__index = _G});
    local nStart = assert(sMain:find("    local function refreshPrintOverlay()", 1, true));
    local nEnd = assert(sMain:find("    if (#tPrintErrors", nStart, true));
    local nKey = assert(sMain:find("    dFrame:Connect(wx.wxEVT_CHAR_HOOK", nEnd, true));
    local nMenu = assert(sMain:find("    local oMenuBar =", nKey, true));
    local fRestore = assert(load(sMain:sub(nStart, nEnd - 1)..sMain:sub(nKey, nMenu - 1)..
        "\nreturn restorePrintOverlay;", "Main print controls", "t", tEnvironment))();
    tCurrent = "one";
    fRestore(tCurrent);
    assert(tEnvironment.tState.printMeasurements == true);
    assert(tEnvironment.bPrintOverlay and tEnvironment.tPrintProfile == tPoker and tEnvironment.tState.printOpacity == 37);
    fKey({});
    assert(not tEnvironment.bPrintOverlay and not tSaved.one[2]);
    tCurrent = "two";
    fRestore(tCurrent);
    assert(tEnvironment.tState.printMeasurements == false);
    assert(not tEnvironment.bPrintOverlay and not tEnvironment.tPrintProfile and tEnvironment.tState.printOpacity == 100);
    fKey({});
    assert(tSaved.two[2] and not tSaved.one[2]);
    fRestore("three");
    assert(not tEnvironment.tPrintProfile and tEnvironment.sPrintStatus:find("unavailable", 1, true));
    assert(tEnvironment.tState.printOpacity == 0);
    fRestore("four");
    assert(tEnvironment.sPrintStatus:find("Size mismatch", 1, true));
    fRestore("one");
    assert(not tEnvironment.bPrintOverlay and tEnvironment.tPrintProfile == tPoker and tEnvironment.tState.printOpacity == 37);

    -- Real filesystem category discovery, including a malformed profile and ignored root file.
    local pTemporary = os.tmpname(); os.remove(pTemporary); pTemporary = pTemporary.."-overlays";
    assert(pTemporary:lower():sub(1, #os.getenv("TEMP")) == os.getenv("TEMP"):lower());
    assert(io.mkdir(pTemporary.."/Second Category")); assert(io.mkdir(pTemporary.."/First Category"));
    local function write(pFile, sText)
        local oFile = assert(io.open(pFile, "wb")); oFile:write(sText); oFile:close();
    end
    write(pTemporary.."/Second Category/Readable.lua", read(_pScripts.."PrintOverlays/The Game Crafter/PokerDeck.lua"));
    write(pTemporary.."/First Category/Invalid.lua", "return {Name = 'Invalid'}");
    write(pTemporary.."/Ignored.lua", "error('root files are not profiles')");
    local tDiscovered, tInvalid = Catalog.load(pTemporary);
    assert(#tDiscovered == 2 and tDiscovered[1].Name == "First Category" and #tInvalid == 1);
    assert(tDiscovered[2].Profiles[1].ID == "Second Category/Readable.lua");
    assert(io.rmdir(pTemporary));
    local nArt = assert(sMain:find("oDC:DrawBitmap(oScaled", 1, true));
    local nOverlay = assert(sMain:find("Forge.DrawOverlay(oDC", nArt, true));
    local nGuides = assert(sMain:find("if (tState.overlay) then", nArt, true));
    assert(nArt < nOverlay and nOverlay < nGuides);
    for _, sExporter in ipairs({"PNG", "HTML", "Atlas", "Zip"}) do
        assert(not read(_pScripts.."Exporters/Exporter"..sExporter..".lua"):find("DrawOverlay", 1, true));
    end
    print("PASS: 30 profiles, 60 native scaled overlays, safe/bleed pixels, guides on top, off/mismatch, stored pixels, front/back PNG equality, preview call order, folder/file discovery, invalid profiles, shortcut dispatch, per-set restoration and missing selections.");
end

local bOK, sError = xpcall(run, debug.traceback);
if (not bOK) then io.stderr:write(sError.."\n"); end
-- wxLua can retain its application loop after a console-only test.
os.exit(bOK and 0 or 1);
