-- Native, offscreen regression. All settings writes use an in-memory INI double.
-- Run from Studio/Bin: lua ../Scripts/Tests/Keybinds.lua
package.path = "../Scripts/Plugins/?.lua;"..package.path;
require("LuaEx.init");
require("LuaEx.lib.lxc").loadFiles({"../Scripts/Keybinds.lxc"}, _G);
package.path = "../Scripts/?.lua;"..package.path;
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
package.loaded["Windows.Editors.Common"] = {model = function() return {files = {}, save = function() end}; end};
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
local tPrint = Options.create(dParent, {cardSet = tCard});
check(tPrint.controls.printEnabled:GetValue(), "Restore overlay checkbox");
check(tPrint.controls.printProfile:GetStringSelection() == "Euro Poker Deck", "Restore selected print profile");
tPrint.controls.printEnabled:SetValue(false); tPrint.apply();
check(tSaved["PrintOverlay:test-game:test-set"].Enabled == "0", "Save overlay state in original section");
tPrint.dialog:Destroy(); dParent:Destroy();
print("PASS: "..nChecks.." keybinding and native Options checks; no application settings or game files modified.");
