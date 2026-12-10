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
            assert(#tCategory.Profiles == 24);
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
    -- Construct only the new native controls in a never-shown fixture window.
    local dFixture = wx.wxFrame(wx.NULL, wx.wxID_ANY, "Print overlay test");
    local dPanel = wx.wxPanel(dFixture, wx.wxID_ANY);
    local nControlsStart = assert(sMain:find("    local oPrintControls =", 1, true));
    local nControlsEnd = assert(sMain:find("    local dCoordinates =", nControlsStart, true));
    local tControlEnvironment = setmetatable({wx = wx, dPanel = dPanel, PrintOverlays = Catalog}, {__index = _G});
    local oControls, oToggle, oCategory, oProfile, oStatus = assert(load(sMain:sub(nControlsStart, nControlsEnd - 1)..
        "\nreturn oPrintControls, oPrintToggle, oPrintCategory, oPrintProfile, oPrintStatus;", "Native print controls", "t", tControlEnvironment))();
    local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    oLayout:Add(oControls, 0, wx.wxEXPAND); oLayout:Add(oStatus, 0, wx.wxEXPAND);
    dPanel:SetSizer(oLayout);
    for _, nWidth in ipairs({360, 760}) do
        dPanel:SetSize(nWidth, 120); dPanel:Layout();
        assert(oControls:GetMinSize():GetWidth() <= nWidth);
        for _, oControl in ipairs({oToggle, oCategory, oProfile}) do
            assert(oControl:GetPosition():GetX() >= 0);
            assert(oControl:GetPosition():GetX() + oControl:GetSize():GetWidth() <= nWidth);
        end
    end
    assert(not dFixture:IsShown()); dFixture:Destroy();
    -- Exercise the actual Main selection handlers without constructing a window.
    local function control()
        return {
            Items = {}, Selection = 0, Value = false,
            Append = function(self, sText) self.Items[#self.Items + 1] = sText; end,
            Clear = function(self) self.Items = {}; end,
            SetSelection = function(self, nIndex) self.Selection = nIndex; end,
            GetSelection = function(self) return self.Selection; end,
            SetValue = function(self, bValue) self.Value = bValue; end,
            GetValue = function(self) return self.Value; end,
            SetLabel = function(self, sText) self.Label = sText; end,
            SetToolTip = function(self, sText) self.ToolTip = sText; end,
            Enable = function(self, bValue) self.Enabled = bValue; end,
            Connect = function(self, nEvent, fHandler) self.Handler = fHandler; end,
        };
    end
    local tSaved, nRefreshes = {}, 0;
    local tEnvironment = setmetatable({
        PrintOverlays = Catalog, wx = wx, FS = FS,
        nCardWidth = 825, nCardHeight = 1125,
        oPrintCategory = control(), oPrintProfile = control(), oPrintToggle = control(), oPrintStatus = control(),
        tPrintCategories = {{Name = "The Game Crafter", Profiles = {tPoker}}, {Name = "Another Folder", Profiles = {tProfiles["TarotDeck.lua"]}}},
        tPrintErrors = {},
        protect = function(fHandler) return fHandler; end,
        reportError = error,
        dCanvas = {Refresh = function() nRefreshes = nRefreshes + 1; end},
        INIFile = {
            GetValue = function(_, sSection, sKey) return tSaved[sSection.."/"..sKey] or ""; end,
            SetValue = function(_, sSection, sKey, sValue) tSaved[sSection.."/"..sKey] = sValue; end,
        },
    }, {__index = _G});
    local nStart = assert(sMain:find("    local function refreshPrintOverlay()", 1, true));
    local nEnd = assert(sMain:find("    oGuides:Connect", nStart, true));
    local fRestore = assert(load(sMain:sub(nStart, nEnd - 1).."\nreturn restorePrintOverlay;", "Main print controls", "t", tEnvironment))();
    local function cardSet(sID)
        return {GetGameUUID = function() return "test-game"; end, GetUUID = function() return sID; end};
    end
    fRestore(cardSet("one"));
    assert(not tEnvironment.oPrintToggle:GetValue() and tEnvironment.tPrintProfile == nil);
    tEnvironment.oPrintCategory:SetSelection(1); tEnvironment.oPrintCategory.Handler();
    assert(tEnvironment.oPrintProfile.Items[2] == "Poker Deck");
    tEnvironment.oPrintProfile:SetSelection(1); tEnvironment.oPrintProfile.Handler();
    tEnvironment.oPrintToggle:SetValue(true); tEnvironment.oPrintToggle.Handler();
    assert(tEnvironment.tPrintProfile == tPoker);
    fRestore(cardSet("two")); assert(not tEnvironment.oPrintToggle:GetValue() and not tEnvironment.tPrintProfile);
    fRestore(cardSet("one")); assert(tEnvironment.oPrintToggle:GetValue() and tEnvironment.tPrintProfile == tPoker);
    tEnvironment.oPrintCategory:SetSelection(2); tEnvironment.oPrintCategory.Handler();
    assert(not tEnvironment.tPrintProfile and tEnvironment.oPrintProfile.Items[2] == "Tarot Deck");
    tEnvironment.oPrintProfile:SetSelection(1); tEnvironment.oPrintProfile.Handler();
    assert(tEnvironment.oPrintStatus.Label:find("Size mismatch", 1, true));
    tSaved["PrintOverlay:test-game:one/Profile"] = "Missing/Removed.lua";
    fRestore(cardSet("one")); assert(not tEnvironment.tPrintProfile and tEnvironment.oPrintStatus.Label:find("unavailable", 1, true));
    assert(nRefreshes > 0);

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
    print("PASS: 24 profiles, 48 native scaled overlays, safe/bleed pixels, guides on top, off/mismatch, stored pixels, front/back PNG equality, preview call order, native controls at 360/760px, folder/file discovery, invalid profiles, category switching, per-set persistence and missing selections.");
end

local bOK, sError = xpcall(run, debug.traceback);
if (not bOK) then io.stderr:write(sError.."\n"); end
-- wxLua can retain its application loop after a console-only test.
os.exit(bOK and 0 or 1);
