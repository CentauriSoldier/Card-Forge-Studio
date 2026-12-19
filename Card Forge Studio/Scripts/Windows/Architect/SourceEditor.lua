--[[!
@fqxn CFS.Windows.Architect.SourceEditor
@desc Game-specific Lua source tabs hosted by Architect. Opening or checking a
    script does not execute it. Architect restores missing built-ins when opening the game.
!]]
local wx = require("wx");
local Common = require("Windows.Editors.Common");
local GameEnv = require("Architect.GameEnv");
local SourceEditor = {};

--[[!
@fqxn CFS.Windows.Architect.SourceEditor.completion
@pulsarlua function SourceEditor.completion
@desc Read documentation for published symbols once per editor window.
@param table tEnv Gameplay globals for this session.
@param table tRules Optional rule definitions for the editor.
@ret table tSource Completion entries and their documentation.
!]]
function SourceEditor.completion(tEnv, tRules)
    local tPaths = {_Scripts.."/Globals/UserEnv.lua"};
    for sClass in pairs(tEnv.CFE) do
        tPaths[#tPaths+1] = _Scripts.."/Architect/API/"..sClass..".lxc";
    end
    local tDocs = require("Autocomplete").Documentation(tPaths);
    local tItems = GameEnv.getCompletionEntries(tEnv, tDocs);
    local tVisible = {};
    for _, tItem in ipairs(tItems) do
        local sName = tItem.name;
        tVisible[sName] = tDocs[sName] or {
            kind=tItem.kind, description="Available in the gameplay env.",
            parameters={}, parameterDetails={}, returns={},
        };
    end
    -- Include explicit public names from the same Lua files as the Game Editor.
    -- Keep game docs separate so they cannot replace built-in API help.
    local tGamePaths = {};
    for _, tFile in ipairs(require("Windows.GameEditor").files(FS.Game.Scripts, FS.Game.ENV, FS.Game.CFG)) do
        if (tFile.kind == "lua") then
            tGamePaths[#tGamePaths+1] = tFile.path;
        end
    end
    local tBuiltIns = {};
    for sName in pairs(tVisible) do tBuiltIns[sName] = true; end
    for sName, tDoc in pairs(require("Autocomplete").Documentation(tGamePaths)) do
        local sRoot = sName:match("^[%a_][%w_]*");
        if (sRoot and not tBuiltIns[sRoot] and not tVisible[sName] and tDoc.kind) then
            tVisible[sName] = tDoc;
            tItems[#tItems+1] = {name=sName, kind=tDoc.kind};
        end
    end
    if (tRules) then require("Architect.Rules").complete({items=tItems, docs=tVisible}, tRules); end
    table.sort(tItems, function(tLeft, tRight) return tLeft.name < tRight.name; end);
    return {items=tItems, docs=tVisible};
end

--[[!
@fqxn CFS.Windows.Architect.SourceEditor.order
@desc Edit a copy of the custom load order. Cancel leaves the files in place.
@param any dParent Editor frame.
@param table tFiles Custom files in their current order.
@param number nSelected Selected file index.
@ret table|nil tIndices Original file indices in the requested order.
!]]
local function order(dParent, tFiles, nSelected)
    local d = wx.wxDialog(dParent, wx.wxID_ANY, "Custom Script Load Order", wx.wxDefaultPosition,
        wx.wxSize(440, 420), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local oList = wx.wxListBox(d, wx.wxID_ANY);
    local tIndices = {};
    for i, tFile in ipairs(tFiles) do
        tIndices[i] = i;
        oList:Append(tFile.name);
    end
    oList:SetSelection(nSelected-1);
    oBody:Add(wx.wxStaticText(d, wx.wxID_ANY, "Built-ins load first. Custom files load from top to bottom."), 0, wx.wxALL, 10);
    oBody:Add(oList, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 10);
    local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    for _, nStep in ipairs({-1, 1}) do
        local oButton = wx.wxButton(d, wx.wxID_ANY, nStep == -1 and "Move Up" or "Move Down");
        oRow:Add(oButton, 0, wx.wxRIGHT, 6);
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            local i = oList:GetSelection()+1;
            local j = i+nStep;
            if (tIndices[i] and tIndices[j]) then
                tIndices[i], tIndices[j] = tIndices[j], tIndices[i];
                oList:SetString(i-1, tFiles[tIndices[i]].name);
                oList:SetString(j-1, tFiles[tIndices[j]].name);
                oList:SetSelection(j-1);
            end
        end);
    end
    oBody:Add(oRow, 0, wx.wxALL, 10);
    oBody:Add(d:CreateButtonSizer(wx.wxOK + wx.wxCANCEL), 0, wx.wxEXPAND + wx.wxALL, 10);
    d:SetSizer(oBody);
    local bOK = require("Windows.WindowState").showModal(d) == wx.wxID_OK;
    d:Destroy();
    if (bOK) then return tIndices; end
end

--[[!
@fqxn CFS.Windows.Architect.SourceEditor.create
@pulsarlua function SourceEditor.create
@desc Edit game-wide scripts in load order. Save writes Lua files independently of the layout.
@param any dParent Architect frame.
@param table tSession Current Architect session.
@param function fClosed Release the window reference.
@ret table tEditor Engine Script Editor controls and actions.
!]]
function SourceEditor.create(dParent, tSession, fClosed)
    local EditorSettings = require("Windows.EditorSettings");
    local WindowState = require("Windows.WindowState");
    local tLibrary = require("Architect.EngineScripts").prepare(FS.Game.Scripts);
    local tSource = SourceEditor.completion(tSession.env, require("Architect.Rules").decode(tSession.rules.saved));
    local tFiles = {};
    for _, tGroup in ipairs(tLibrary.groups) do
        for _, tFile in ipairs(tGroup) do tFiles[#tFiles+1] = tFile; end
    end
    local tModel = Common.model(tFiles);
    for i, tFile in ipairs(tFiles) do tFile.draft = tModel.files[i]; end

    local sTitle = "Engine Script Editor - "..tSession.game.name;
    local dFrame = wx.wxFrame(dParent, wx.wxID_ANY, sTitle, wx.wxDefaultPosition, wx.wxSize(1100, 750));
    dFrame:SetMinSize(wx.wxSize(880, 520));
    WindowState.register("ArchitectSourceEditor", {savePosition=true, saveSize=true, saveVisible=false});
    local oState = WindowState.bind(dFrame, "ArchitectSourceEditor");
    local dPanel = wx.wxPanel(dFrame, wx.wxID_ANY);
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local oGroups = wx.wxNotebook(dPanel, wx.wxID_ANY);
    for _, tGroup in ipairs(tLibrary.groups) do
        oGroups:AddPage(wx.wxPanel(oGroups, wx.wxID_ANY), tGroup.name);
    end
    oGroups:SetMinSize(wx.wxSize(-1, 34));
    local oFiles = wxaui.wxAuiNotebook(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(-1, 38),
        wxaui.wxAUI_NB_TOP + wxaui.wxAUI_NB_SCROLL_BUTTONS);
    oFiles:SetArtProvider(wxaui.wxAuiDefaultTabArt());
    local oHint = wx.wxStaticText(dPanel, wx.wxID_ANY, "");
    local oCode = wxstc.wxStyledTextCtrl(dPanel, wx.wxID_ANY);
    local tFind = EditorSettings.findBar(dPanel, function() return oCode; end);
    EditorSettings.configure(oCode, "lua", tFind.focus);
    require("Autocomplete").Attach(oCode, false, tSource);
    local oBar, oTheme, oSize, fUnregister = EditorSettings.bar(dPanel, {oCode}, tFind, tSource);
    oBody:Add(oBar, 0, wx.wxEXPAND + wx.wxALL, 8);
    local nSides = wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT;
    oBody:Add(oGroups, 0, nSides, 8);
    local oTools = wx.wxBoxSizer(wx.wxHORIZONTAL);
    oBody:Add(oTools, 0, nSides, 8);
    oBody:Add(oFiles, 0, nSides, 8);
    oBody:Add(oHint, 0, wx.wxALL, 10);
    oBody:Add(oCode, 1, nSides, 8);
    local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oSave = wx.wxButton(dPanel, wx.wxID_SAVE, "Save");
    local oClose = wx.wxButton(dPanel, wx.wxID_CLOSE, "Close");
    oButtons:AddStretchSpacer();
    oButtons:Add(oSave, 0, wx.wxRIGHT, 8);
    oButtons:Add(oClose);
    oBody:Add(oButtons, 0, wx.wxEXPAND + wx.wxALL, 8);
    dPanel:SetSizer(oBody);

    local tActive, tButtons, tSelections = nil, {}, {};
    local bLoading, bClosed = false, false;
    local function refresh()
        local bDirty = tModel.dirty();
        oSave:Enable(bDirty);
        dFrame:SetTitle(sTitle..(bDirty and " *" or ""));
    end
    local function selectFile(i)
        local nGroup = oGroups:GetSelection()+1;
        tSelections[nGroup] = i;
        tActive = tLibrary.groups[nGroup][i];
        bLoading = true;
        oCode:SetText(tActive and tActive.draft.text or "");
        oCode:EmptyUndoBuffer();
        oCode:Enable(tActive ~= nil);
        local sHint = tActive and tActive.hint or "Click Add File to create your first custom script. Custom files load after the built-ins.";
        oHint:SetLabel(sHint);
        oHint:SetToolTip(sHint);
        bLoading = false;
        refresh();
        dPanel:Layout();
    end
    local function showGroup(nIndex)
        bLoading = true;
        local nGroup = oGroups:GetSelection()+1;
        local tGroup = tLibrary.groups[nGroup];
        local bCustom = nGroup == tLibrary.custom;
        for sName, oButton in pairs(tButtons) do
            oButton:Show(bCustom);
            oButton:Enable(bCustom and (sName == "Add File" or #tGroup > (sName == "Load Order" and 1 or 0)));
        end
        while (oFiles:GetPageCount() > 0) do oFiles:DeletePage(oFiles:GetPageCount()-1); end
        for i, tFile in ipairs(tGroup) do
            oFiles:AddPage(wx.wxPanel(oFiles, wx.wxID_ANY), tFile.name);
            oFiles:SetPageToolTip(i-1, tFile.hint);
        end
        local i = math.max(1, math.min(nIndex or tSelections[nGroup] or 1, #tGroup));
        oFiles:Show(#tGroup > 0);
        if (#tGroup > 0) then oFiles:SetSelection(i-1); end
        selectFile(i);
    end
    local function attempt(fAction)
        local bOK, sError = pcall(fAction);
        if (not bOK) then wx.wxMessageBox(tostring(sError), "Engine Scripts", wx.wxOK + wx.wxICON_ERROR, dFrame); end
        return bOK;
    end
    local function action(sName, sTip, fAction)
        local oButton = wx.wxButton(dPanel, wx.wxID_ANY, sName);
        tButtons[sName] = oButton;
        oButton:SetToolTip(sTip);
        oTools:Add(oButton, 0, wx.wxRIGHT + wx.wxBOTTOM, 6);
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            if (oGroups:GetSelection()+1 == tLibrary.custom) then
                attempt(function() fAction(tLibrary.groups[tLibrary.custom], oFiles:GetSelection()+1); end);
            end
        end);
    end
    action("Add File", "Create a Lua file at the end of the custom load order.", function()
        local sName = wx.wxGetTextFromUser("Lua filename", "Add File", "", dFrame):trim();
        if (sName == "") then return; end
        tLibrary.add(sName);
        local tGroup = tLibrary.groups[tLibrary.custom];
        local tFile = tGroup[#tGroup];
        tFile.draft = Common.model({tFile}).files[1];
        tModel.files[#tModel.files+1] = tFile.draft;
        showGroup(#tGroup);
    end);
    action("Rename", "Rename this file on disk and keep its position.", function(tGroup, i)
        local sName = wx.wxGetTextFromUser("Lua filename", "Rename", tGroup[i].name, dFrame):trim();
        if (sName == "" or sName == tGroup[i].name) then return; end
        tLibrary.rename(i, sName);
        local tFile = tLibrary.groups[tLibrary.custom][i];
        tFile.draft = tGroup[i].draft;
        tFile.draft.name, tFile.draft.path = tFile.name, tFile.path;
        showGroup(i);
    end);
    action("Delete", "Delete this file and its unsaved edits after confirmation.", function(tGroup, i)
        local tFile = tGroup[i];
        if (wx.wxMessageBox("Permanently delete "..tFile.name.." and any unsaved edits?", "Delete Script",
            wx.wxYES_NO + wx.wxNO_DEFAULT + wx.wxICON_WARNING, dFrame) ~= wx.wxYES) then return; end
        tLibrary.remove(i, tFile.draft.original);
        for j, tDraft in ipairs(tModel.files) do
            if (tDraft == tFile.draft) then table.remove(tModel.files, j); break; end
        end
        showGroup(i);
    end);
    action("Load Order", "Change the order of custom files. Built-in files always load first.", function(tGroup, i)
        local tIndices = order(dFrame, tGroup, i);
        if (not tIndices) then return; end
        tLibrary.reorder(tIndices);
        for j, nOld in ipairs(tIndices) do if (nOld == i) then showGroup(j); break; end end
    end);

    local function save()
        return attempt(function()
            if (tActive) then tActive.draft.text = EditorSettings.cleanControl(oCode); end
            for _, tFile in ipairs(tModel.files) do
                if (tFile.text ~= tFile.original) then tFile.text = EditorSettings.prepareSave(tFile.text); end
            end
            tModel.save();
            refresh();
        end);
    end
    oCode:Connect(wxstc.wxEVT_STC_CHANGE, function()
        if (not bLoading and tActive) then
            tActive.draft.text = oCode:GetText();
            refresh();
        end
    end);
    oGroups:Connect(wx.wxEVT_COMMAND_NOTEBOOK_PAGE_CHANGED, function(oEvent)
        if (not bLoading) then showGroup(); end
        oEvent:Skip();
    end);
    oFiles:Connect(wxaui.wxEVT_COMMAND_AUINOTEBOOK_PAGE_CHANGED, function(oEvent)
        if (not bLoading and oFiles:GetSelection() >= 0) then selectFile(oFiles:GetSelection()+1); end
        oEvent:Skip();
    end);
    oSave:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() save(); end);
    oClose:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() dFrame:Close(); end);
    dFrame:Connect(wx.wxEVT_CHAR_HOOK, function(oEvent)
        if (CFS.Keybinds.Matches("Script Editor", "Save", oEvent)) then save();
        else oEvent:Skip(); end
    end);
    dFrame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
        if (tModel.dirty()) then
            local nAnswer = wx.wxMessageBox("Save changes to Engine Scripts before closing?", "Engine Scripts",
                wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION, dFrame);
            if (nAnswer == wx.wxCANCEL or (nAnswer == wx.wxYES and not save())) then oEvent:Veto(); return; end
        end
        bClosed = true;
        if (fUnregister) then fUnregister(); end
        oState.close();
        fClosed();
        oEvent:Skip();
    end);
    showGroup(1);
    dFrame:Show(true);
    dFrame:Layout();
    return {frame=dFrame, groups=oGroups, files=oFiles, buttons=tButtons, code=oCode, save=save,
        close=function() return bClosed or dFrame:Close(); end,
        show=function() dFrame:Show(true); dFrame:Raise(); end};
end

return SourceEditor;