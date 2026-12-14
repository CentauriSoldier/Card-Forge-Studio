-- Native offscreen regression with in-memory application settings and temporary card metadata.
-- Run from Studio/Bin: lua ../Scripts/Tests/Keybinds.lua
local pScripts = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."../";
package.path = pScripts.."Plugins/?.lua;"..package.path;
require("LuaEx.init");
require("LuaEx.lib.lxc").loadFiles({pScripts.."Keybinds.lxc"}, _G);
package.path = pScripts.."?.lua;"..package.path;
local wx = require("wx");
local tSaved = {CodeEditor = {FindKey = "71", FindModifiers = tostring(wx.wxMOD_CONTROL)}};
FS = {AppCFG = "isolated", Game = {}, CardSet = {}};
INIFile = {
    GetValue = function(_, sSection, sKey) return (tSaved[sSection] or {})[sKey] or ""; end,
    SetValue = function(_, sSection, sKey, sValue)
        tSaved[sSection] = tSaved[sSection] or {}; tSaved[sSection][sKey] = sValue;
    end,
    DeleteValue = function(_, sSection, sKey) if (tSaved[sSection]) then tSaved[sSection][sKey] = nil; end end,
};
INIFile.CreateReader = function(pFile)
    return {GetValue = function(...) return INIFile.GetValue(pFile, ...); end};
end
local Keybinds = CFS.Keybinds;
local nChecks = 0;
local function check(bOK, sMessage) assert(bOK, sMessage); nChecks = nChecks + 1; end
local function event(sChord)
    local nKey, nModifiers = Keybinds.Decode(sChord);
    return {GetKeyCode = function() return nKey; end, GetModifiers = function() return nModifiers; end};
end
check(Keybinds.Get("Script Editor", "Find") == "Ctrl+G", "Legacy custom binding must survive");
check(Keybinds.Get("Forge", "PrintOverlay") == "Ctrl+Shift+O", "Overlay default");
check(not pcall(function() Keybinds._tDefaults = {}; end), "Private defaults must reject writes");
check(not pcall(function() return Keybinds._tCurrent; end), "Private current state must reject reads");
local tSnapshot = Keybinds.Snapshot();
check(not pcall(function() tSnapshot.Forge.PrintOverlay = "A"; end), "Snapshot must be recursively read-only");
check(not pcall(function() Keybinds.Entries("Forge")[1].current = "A"; end), "Entry must be read-only");
check(not pcall(function() setmetatable(tSnapshot, {}); end), "Snapshot metatable must be protected");
local tDraft = {["Forge"] = {PrintOverlay = "Ctrl+Alt+O"}};
Keybinds.Apply(tDraft); tDraft.Forge.PrintOverlay = "Ctrl+B";
check(Keybinds.Get("Forge", "PrintOverlay") == "Ctrl+Alt+O", "Apply must not retain caller tables");
check(tSnapshot.Forge.PrintOverlay == "Ctrl+Shift+O", "Snapshots must not mutate retroactively");
check(Keybinds.Matches("Forge", "PrintOverlay", event("Ctrl+Alt+O")), "Reassigned shortcut must work");
check(not Keybinds.Matches("Forge", "PrintOverlay", event("Ctrl+Shift+O")), "Old shortcut must stop working");
Keybinds.Reset("Forge", "PrintOverlay");
check(tSaved["Keybind-Forge"].PrintOverlay == nil, "Reset must remove override");
Keybinds.Apply({["Script Editor"] = {Find = "Ctrl+G"}});
check(tSaved.CodeEditor.FindKey == nil and tSaved["Keybind-Script Editor"].Find == "Ctrl+G", "Legacy migration");
Keybinds.Reset("Script Editor", "Find");
check(Keybinds.Get("Script Editor", "Find") == "Ctrl+F" and tSaved["Keybind-Script Editor"].Find == nil, "Reset must not revive legacy override");
check(not pcall(Keybinds.Apply, {Forge = {Front = "Right"}}), "Reject same-context collision");
check(Keybinds.Get("Forge", "Front") == "Left", "Failed validation must preserve bindings");
Keybinds.Apply({Forge = {Front = "Right", Back = "Left"}});
check(Keybinds.Get("Forge", "Back") == "Left", "Batch swaps must work");
Keybinds.Apply({Forge = {Front = "Left", Back = "Right", PrintOverlay = ""}});
check(tSaved["Keybind-Forge"].PrintOverlay == "None", "Explicitly unassigned differs from absent override");
check(not Keybinds.Matches("Forge", "PrintOverlay", event("Ctrl+Shift+O")), "Unassigned shortcut must not fire");
Keybinds.Reset("Forge", "PrintOverlay");
check(not pcall(Keybinds.Validate, {Forge = {PrintOverlay = "Alt+F4"}}), "Reserved OS close key");
check(not pcall(Keybinds.Validate, {Forge = {PrintOverlay = "O"}}), "Typing must not trigger commands");
check(not pcall(Keybinds.Validate, {["Forge Guides"] = {Both = "Ctrl+B"}}), "Mouse commands require a mouse chord");
for _, sContext in ipairs(Keybinds.Contexts()) do
    for _, tEntry in ipairs(Keybinds.Entries(sContext)) do
        check(pcall(Keybinds.Decode, tEntry.default), "Every default must decode");
    end
end

-- Verify transport, rollback and consumers against the real class API.
local JSON = require("Manual.Lib.dkjson");
local tWire = assert(JSON.decode(JSON.encode(Keybinds.Snapshot())));
check(tWire.Forge.PrintOverlay == "Ctrl+Shift+O", "Read-only snapshots must serialize through the existing manual bridge");
check(not pcall(Keybinds.Validate, {["Code Cell"] = {Close = "Ctrl+S"}}), "Focused contexts must not shadow window Save");
local fSet = INIFile.SetValue;
local nWrites = 0;
INIFile.SetValue = function(...)
    nWrites = nWrites + 1;
    if (nWrites == 2) then error("Simulated persistence failure"); end
    return fSet(...);
end;
check(not pcall(Keybinds.Apply, {Forge = {PrintOverlay = "Ctrl+Alt+O"}, ["Style Editor"] = {ActualSize = "F8"}}), "Failed persistence must fail Apply");
INIFile.SetValue = fSet;
check(Keybinds.Get("Forge", "PrintOverlay") == "Ctrl+Shift+O" and Keybinds.Get("Style Editor", "ActualSize") == "=", "Failed Apply must preserve active bindings");
check((tSaved["Keybind-Forge"] or {}).PrintOverlay == nil and (tSaved["Keybind-Style Editor"] or {}).ActualSize == nil, "Failed Apply must restore persisted overrides");
local dEditorParent = wx.wxFrame(wx.NULL, wx.wxID_ANY, "Offscreen editor regression");
local oCode = wxstc.wxStyledTextCtrl(dEditorParent, wx.wxID_ANY);
local Settings = require("Windows.EditorSettings");
local nFind = 0;
local fKey;
local oProxy = setmetatable({}, {__index = function(_, sMethod)
    if (sMethod == "Connect") then return function(_, nEvent, fCallback)
        if (nEvent == wx.wxEVT_KEY_DOWN) then fKey = fCallback; end
    end; end
    return function(_, ...) return oCode[sMethod](oCode, ...); end;
end});
Settings.configure(oProxy, "lua", function() nFind = nFind + 1; end);
local function key(sChord)
    local nKey, nModifiers = Keybinds.Decode(sChord);
    local oEvent = {GetKeyCode = function() return nKey; end, GetModifiers = function() return nModifiers; end, Skip = function() end};
    fKey(oEvent);
end
key("Ctrl+F"); check(nFind == 1, "Native editor Find default");
Keybinds.Apply({["Script Editor"] = {Find = "Ctrl+G"}});
key("Ctrl+F"); check(nFind == 1, "Native editor old Find shortcut disabled");
key("Ctrl+G"); check(nFind == 2, "Native editor new Find shortcut active without reopening");
Keybinds.Reset("Script Editor", "Find");
oCode:SetEOLMode(wxstc.wxSTC_EOL_LF); oCode:SetText("one\ntwo"); oCode:SetSelection(0, 3);
key("Ctrl+Shift+D"); check(oCode:GetText() == "one\none\ntwo", "Native duplicate-line dispatch: "..string.format("%q", oCode:GetText()));
key("Ctrl+Z"); check(oCode:GetText() == "one\ntwo", "Native Undo dispatch");
dEditorParent:Destroy();

-- Construct the actual native Options controls without showing the app.
local INI = require("Plugins.INI");
CFS.Log = {Note = function() end};
local dParent = wx.wxFrame(wx.NULL, wx.wxID_ANY, "Offscreen keybinding regression");
local Options = require("Windows.Options");
local tWindow = Options.create(dParent, {});
check(tWindow.categories:GetString(0) == "General", "General must be first");
local sPrevious = "";
for nIndex = 1, tWindow.categories:GetCount() - 1 do
    local sName = tWindow.categories:GetString(nIndex);
    check(sName >= sPrevious, "Other categories must be alphabetical"); sPrevious = sName;
end
check(tWindow.controls.keybindings.Forge.PrintOverlay:GetValue() == "Ctrl+Shift+O", "Key Map must reflect active class binding");
tWindow.controls.keybindings.Forge.PrintOverlay:ChangeValue("Ctrl+Alt+O");
check(Keybinds.Get("Forge", "PrintOverlay") == "Ctrl+Shift+O", "Draft must not apply immediately");
tWindow.apply();
check(Keybinds.Get("Forge", "PrintOverlay") == "Ctrl+Alt+O", "Options Apply must commit binding");
tWindow.controls.keybindings.Forge.PrintOverlay:ChangeValue("Ctrl+Shift+P");
tWindow.dialog:Destroy();
check(Keybinds.Get("Forge", "PrintOverlay") == "Ctrl+Alt+O", "Closing without Apply must discard edits");
local tCard = {GetGameUUID = function() return "test-game"; end, GetUUID = function() return "test-set"; end};
tSaved["PrintOverlay:test-game:test-set"] = {Profile = "The Game Crafter/EuroPokerDeck.lua", Enabled = "1"};
local pOne, pTwo = os.tmpname(), os.tmpname();
local function fixture(pFile, sExtra)
    local hFile = assert(io.open(pFile, "wb"));
    assert(hFile:write("[SETTINGS]\r\nName=Fixture\r\nCardWidth=825\r\nCardHeight=1125\r\n"..sExtra.."[Data.Sort]\r\nOrder=Append\r\n"));
    assert(hFile:close());
end
fixture(pOne, "");
fixture(pTwo, "PrintOverlayProfile=Missing/Removed.lua\r\nPrintOverlayOpacity=0\r\nPrintOverlayEnabled=0\r\n");
local fRead = INIFile.GetValue;
INIFile.GetValue = function(pFile, ...)
    if (pFile == pOne or pFile == pTwo) then return INI.GetValue(pFile, ...); end
    return fRead(pFile, ...);
end
local tPaths = assert(loadfile(pScripts.."Globals/FS.lua", "t", setmetatable({
    require = function(sModule)
        if (sModule == "wx") then return {wxDirExists = function() return true; end}; end
        return require(sModule);
    end,
    _Images = pScripts.."../Images", _Scripts = pScripts, _Docs = "", _AppDataLocal = "isolated", APP_CFG = "settings.ini",
}, {__index = _G})))();
FS.PrintProfileSamples = tPaths.PrintProfileSamples;
CFS.FontStyle = {Get = function() end};
FS.CardSet = {Info = pOne, GetInfoINIPath = function(_, sID) return sID == "test-set" and pOne or pTwo; end,
    GetPrintOverlay = tPaths.CardSet.GetPrintOverlay, GetBackgroundColor = tPaths.CardSet.GetBackgroundColor};
local nChanges = 0;
local tPrint = Options.create(dParent, {cardSet = tCard, changed = function() nChanges = nChanges + 1; end});
check(tPrint.controls.printEnabled:GetValue(), "Restore overlay checkbox");
check(tPrint.controls.printProfile:GetStringSelection() == "Euro Poker Deck", "Restore selected print profile");
check(tPrint.controls.printOpacity:GetValue() == 100, "Legacy opacity default");
local oBook = tPrint.controls.printEnabled:GetParent():GetParent():DynamicCast("wxNotebook");
check(oBook:GetPageText(1) == "Background" and oBook:GetPageText(2) == "Print Profile", "Card set tabs");
check(tPrint.controls.printSample:IsShown() and tPrint.controls.printSample:GetBitmap():IsOk(), "Show selected sample");
local function dispatch(oControl, nType)
    local oEvent = wx.wxCommandEvent(nType, oControl:GetId());
    oEvent:SetEventObject(oControl);
    assert(oControl:GetEventHandler():ProcessEvent(oEvent));
    oEvent:delete();
end
local oProfiles = tPrint.controls.printProfile;
local nSelected = oProfiles:GetSelection();
for nIndex = 0, oProfiles:GetCount() - 1 do
    oProfiles:SetSelection(nIndex);
    dispatch(oProfiles, wx.wxEVT_COMMAND_LISTBOX_SELECTED);
    check(tPrint.controls.printSample:IsShown(), "Sample for "..oProfiles:GetStringSelection());
end
oProfiles:SetSelection(nSelected);
dispatch(oProfiles, wx.wxEVT_COMMAND_LISTBOX_SELECTED);
check(tPrint.controls.printMeasurements == nil, "Units control ruler visibility");
local tLayers = tPrint.controls.printLayers;
check(tLayers.Cut:GetValue() and tLayers.Bleed:GetValue() and tLayers.Safe:GetValue(), "All layers on for older sets");
tLayers.Bleed:SetValue(false);
check(INI.GetValue(pOne, "SETTINGS", "PrintOverlayBleed") ~= "0", "Layer changes wait for Apply");
local tUnits = tPrint.controls.printUnits;
check(tUnits.Pixels:GetValue() and tUnits.Inches:GetValue() and tUnits.Millimeters:GetValue(), "All units by default");
tUnits.Inches:SetValue(false);
dispatch(tUnits.Inches, wx.wxEVT_COMMAND_CHECKBOX_CLICKED);
tPrint.controls.printOpacity:SetValue(37);
dispatch(tPrint.controls.printOpacity, wx.wxEVT_COMMAND_SLIDER_UPDATED);
check(nChanges == 0 and INI.GetValue(pOne, "SETTINGS", "PrintOverlayInches") ~= "0", "Draft stays in Options");
tPrint.controls.printEnabled:SetValue(false);
check(tPrint.apply(), "Apply overlay settings");
check(nChanges == 1, "Apply refreshes Forge once");
tUnits.Inches:SetValue(true);
dispatch(tUnits.Inches, wx.wxEVT_COMMAND_CHECKBOX_CLICKED);
check(nChanges == 1, "Editing after Apply stays local");
tPrint.dialog:Destroy();
check(tSaved["PrintOverlay:test-game:test-set"].Enabled == "1", "Leave legacy preferences intact");
local sProfile, bEnabled, nOpacity = FS.CardSet.GetPrintOverlay(pOne, tCard);
check(sProfile == "The Game Crafter/EuroPokerDeck.lua" and not bEnabled and nOpacity == 37, "Read migrated set");
Options.togglePrintOverlay(tCard);
check(INI.GetValue(pOne, "SETTINGS", "PrintOverlayEnabled") == "1", "Toggle persists");
check(INI.GetValue(pOne, "Data.Sort", "Order") == "Append", "Preserve sort section");
FS.CardSet.Info = pTwo;
check(not pcall(Options.togglePrintOverlay, tCard), "Block wrong-set writes");
local tOther = {GetGameUUID = tCard.GetGameUUID, GetUUID = function() return "two"; end};
Options.togglePrintOverlay(tOther);
sProfile, bEnabled, nOpacity = FS.CardSet.GetPrintOverlay(pTwo, tOther);
check(sProfile == "Missing/Removed.lua" and bEnabled and nOpacity == 0, "Retain unavailable profile and zero opacity");
FS.CardSet.Info = pOne;
local tReopen = Options.create(dParent, {cardSet = tCard});
local tReopenedLayers = tReopen.controls.printLayers;
check(tReopenedLayers.Cut:GetValue() and not tReopenedLayers.Bleed:GetValue() and tReopenedLayers.Safe:GetValue(), "Master toggle retains layer choices");
local tOtherLayers = select(6, FS.CardSet.GetPrintOverlay(pTwo, tOther));
check(tOtherLayers.Bleed, "Layer choices are per set");
local tRestored = tReopen.controls.printUnits;
check(tRestored.Pixels:GetValue() and not tRestored.Inches:GetValue() and tRestored.Millimeters:GetValue(), "Retain selected units");
check(tReopen.controls.printOpacity:GetValue() == 37 and tReopen.controls.printEnabled:GetValue(), "Restore set on reopen");
check(tReopen.controls.keybindings.Forge.PrintOverlay:GetValue() == "Ctrl+Alt+O", "Shortcut stays global");
for _, oUnit in pairs(tRestored) do
    oUnit:SetValue(false);
    dispatch(oUnit, wx.wxEVT_COMMAND_CHECKBOX_CLICKED);
end
local oSample = tReopen.controls.printSample:GetBitmap():ConvertToImage();
check(oSample:GetRed(math.floor(oSample:GetWidth() / 2) - 225, oSample:GetHeight() - 107) == 220, "Keep selected Cut row without Forge units");
oSample:delete();
check(tReopen.apply(), "Apply no measurement units");
local _, _, _, bShow, tNone = FS.CardSet.GetPrintOverlay(pOne, tCard);
check(not bShow and not (tNone.Pixels or tNone.Inches or tNone.Millimeters), "No units hides measurements");
local _, _, _, bOther, tDefault = FS.CardSet.GetPrintOverlay(pTwo, tOther);
check(bOther and tDefault.Pixels and tDefault.Inches and tDefault.Millimeters, "Independent set unit defaults");
tRestored.Pixels:SetValue(true);
dispatch(tRestored.Pixels, wx.wxEVT_COMMAND_CHECKBOX_CLICKED);
check(tReopen.apply(), "Apply pixels only");
local _, _, _, bPixels, tPixels = FS.CardSet.GetPrintOverlay(pOne, tCard);
check(bPixels and tPixels.Pixels and not tPixels.Inches and not tPixels.Millimeters, "Enable measurements again");
tReopen.controls.printOpacity:SetValue(95);
tReopen.dialog:Destroy();
check(INI.GetValue(pOne, "SETTINGS", "PrintOverlayOpacity") == "37", "Cancel preserves saved opacity");
assert(os.remove(pOne)); assert(os.remove(pTwo));
dParent:Destroy();
print("PASS: "..nChecks.." keybinding and native Options checks; no application settings or game files modified.");
