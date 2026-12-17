--[[!
@fqxn CFS.Windows.Architect.Events
@desc Edit object callbacks and cross-profile execution order without executing scripts.
!]]
local wx = require("wx");
local WindowState = require("Windows.WindowState");
local Source = require("Windows.Architect.SourceEditor");
local Events = {};
local tCommon = {"OnCreate", "OnSetup", "OnPhaseStart", "OnPhaseEnd", "OnTurnStart", "OnTurnEnd"};
local tArguments = {
    OnCreate="oObject", OnSetup="oObject", OnPhaseStart="oObject, nPhaseID, oPlayer",
    OnPhaseEnd="oObject, nPhaseID, oPlayer", OnTurnStart="oObject, oPlayer", OnTurnEnd="oObject, oPlayer",
    Draw="oObject, oPlayer, tCards", Shuffle="oObject, oPlayer", Search="oObject, oPlayer, tCriteria",
    Place="oObject, oPlayer, tCards, oSource", Remove="oObject, oPlayer, tCards, oDestination",
    Empty="oObject", Full="oObject", Roll="oObject, oPlayer, nFace", Reveal="oObject, tPlayers",
    Select="oObject, oPlayer, tCards", Discard="oObject, oPlayer, tCards",
};
local tPile = {"BeforePlace","OnPlace","BeforeRemove","OnRemove","OnEmpty","OnFull"};
local tExtra = {
    Deck={"BeforeDraw","OnDraw","BeforeShuffle","OnShuffle","BeforeSearch","OnSearch"},
    Discard={"BeforeDiscard","OnDiscard","BeforeSearch","OnSearch"},
    Fan={"BeforeSelect","OnSelect","OnReveal"}, Hand={"BeforeSelect","OnSelect","OnReveal","OnDiscard"},
    Die={"BeforeRoll","OnRoll"},
};

--[[!
@fqxn CFS.Windows.Architect.Events.dialog
@desc Host a cancellable draft. Only OK commits to the unsaved layout.
@param any dParent Architect frame.
@param string sTitle Window title.
@param function fBuild Populate the dialog and return its commit callback.
@ret boolean bApplied Whether edits were accepted.
!]]
local function dialog(dParent, sTitle, fBuild)
    local d = wx.wxDialog(dParent, wx.wxID_ANY, sTitle, wx.wxDefaultPosition,
        wx.wxSize(920,620), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    d:SetMinSize(wx.wxSize(680,440));
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local fApply, fCleanup = fBuild(d, oBody);
    local oButtons = d:CreateButtonSizer(wx.wxOK + wx.wxCANCEL);
    oBody:Add(oButtons, 0, wx.wxEXPAND + wx.wxALL, 10);
    d:SetSizer(oBody);
    d:CentreOnParent();
    d:Connect(wx.wxID_OK, wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        if (fApply()) then d:EndModal(wx.wxID_OK); end
    end);
    local bOK = WindowState.showModal(d) == wx.wxID_OK;
    if (fCleanup) then fCleanup(); end
    d:Destroy();
    return bOK;
end

--[[!
@fqxn CFS.Windows.Architect.Events.editor
@desc Share one code control across ordered phase tabs and the object's general events.
@param any dParent Architect frame.
@param table tLayout Current area.
@param Zone oZone Optional placement. Omit to edit the phases themselves.
@param number nInitial One-based phase index for the phase editor.
@ret boolean bApplied Whether the drafts were accepted.
!]]
local function editor(dParent, tLayout, oZone, nInitial)
    local oEvents = tLayout.events;
    local sTitle = oZone and "Edit Code - "..tLayout.profile.getName().." / "..oZone.getName() or "Phase Editor";
    return dialog(dParent, sTitle, function(d, oBody)
        d:SetSize(wx.wxSize(1080,720));
        d:SetMinSize(wx.wxSize(880,520));
        local tSource = Source.completion(tLayout.session.env);
        local tTabs, tDraft = {}, oZone and oEvents.handlers(oZone);
        local oBook = wx.wxNotebook(d, wx.wxID_ANY);
        local tPhaseEvents = {"OnPhaseStart", "OnPhaseEnd"};

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.addTab
        @desc Add one scope in schedule order and retain its selected event.
        @param string sName Tab title.
        @param string sInfo Timing or scope.
        @param table tNames Available callbacks.
        @param Phase oPhase Optional phase.
        @ret void none No return value.
        !]]
        local function addTab(sName, sInfo, tNames, oPhase)
            local dPage = wx.wxPanel(oBook, wx.wxID_ANY);
            local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
            oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, sInfo), 1, wx.wxALL, 6);
            dPage:SetSizer(oRow);
            tTabs[#tTabs+1] = {names=tNames, phase=oPhase, index=1, name=sName,
                draft=tDraft or oEvents.handlers(oPhase), notes=oPhase and oPhase.getNotes(),
                suffix=oZone and oPhase and ":"..oEvents.phaseID(oPhase) or ""};
            oBook:AddPage(dPage, sName);
        end

        if (oZone) then
            local sKind = tLayout.dice[oZone] and "Die" or tLayout.kinds[oZone] or "Zone";
            local tNames = {};
            for _, sName in ipairs(tCommon) do tNames[#tNames+1] = sName; end
            if (sKind ~= "Die" and sKind ~= "DMZ") then
                for _, sName in ipairs(tPile) do tNames[#tNames+1] = sName; end
            end
            for _, sName in ipairs(tExtra[sKind] or {}) do tNames[#tNames+1] = sName; end
            addTab("General", sKind.." events and default handlers for all phases", tNames);
        end
        for _, oPhase in ipairs(tLayout.phases) do
            local sID = tostring(oEvents.phaseID(oPhase));
            local sName = "PhaseID.ID"..sID;
            local sTiming = oPhase.isSetup() and "Once before the first turn" or "Every turn";
            addTab(oPhase.getName(), sTiming.."   /   "..sName, tPhaseEvents, oPhase);
            if (not tSource.docs[sName]) then tSource.items[#tSource.items+1] = {name=sName, kind="number"}; end
            tSource.docs[sName] = {parameters={}, description="Phase ID "..sID.." for "..oPhase.getName().."."};
        end
        local nCommon = #tSource.items;
        local oSplit = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oList = wx.wxListBox(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(176,-1));
        local oRight = wx.wxBoxSizer(wx.wxVERTICAL);
        local oSignature = wx.wxStaticText(d, wx.wxID_ANY, "");
        local oHint = wx.wxStaticText(d, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(360,-1));
        local oCode = wxstc.wxStyledTextCtrl(d, wx.wxID_ANY);
        local EditorSettings = require("Windows.EditorSettings");
        local tFind = EditorSettings.findBar(d, function() return oCode; end);
        EditorSettings.configure(oCode, "lua", tFind.focus);
        require("Autocomplete").Attach(oCode, false, tSource);
        local oBar, oTheme, oSize, fUnregister = EditorSettings.bar(d, {oCode}, tFind, tSource);
        oBody:Add(oBar, 0, wx.wxEXPAND + wx.wxALL, 10);
        oBody:Add(oBook, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 10);
        oRight:Add(oSignature, 0, wx.wxEXPAND + wx.wxBOTTOM, 6);
        oRight:Add(oHint, 0, wx.wxEXPAND + wx.wxBOTTOM, 8);
        oRight:Add(oCode, 1, wx.wxEXPAND);
        oSplit:Add(oList, 0, wx.wxEXPAND + wx.wxRIGHT, 10);
        oSplit:Add(oRight, 1, wx.wxEXPAND);
        oBody:Add(oSplit, 1, wx.wxEXPAND + wx.wxALL, 10);
        local oNotes;
        if (not oZone) then
            oNotes = wx.wxTextCtrl(d, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(-1,80), wx.wxTE_MULTILINE);
            oBody:Add(wx.wxStaticText(d, wx.wxID_ANY, "Designer notes"), 0, wx.wxLEFT, 10);
            oBody:Add(oNotes, 0, wx.wxEXPAND + wx.wxALL, 10);
        end
        local tActive, sKey;
        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.capture
        @desc Keep the current draft until OK or Cancel.
        @ret void none No return value.
        !]]
        local function capture()
            if (not tActive) then return; end
            tActive.draft[sKey] = oCode:GetText();
            if (oNotes) then tActive.notes = oNotes:GetValue(); end
        end

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.selectEvent
        @desc Refresh code and argument help for one event without running it.
        @param number nTab One-based scope index.
        @param number nIndex Optional one-based event index.
        @ret void none No return value.
        !]]
        local function selectEvent(nTab, nIndex)
            local tTab = tTabs[nTab];
            if (not tTab) then return; end
            nIndex = nIndex or tTab.index;
            if (tActive == tTab and tTab.index == nIndex) then return; end
            capture();
            tActive, tTab.index = tTab, nIndex;
            local sActive = tTab.names[nIndex];
            sKey = sActive..tTab.suffix;
            oList:Clear();
            for _, sName in ipairs(tTab.names) do
                oList:Append(sName..((tTab.draft[sName..tTab.suffix] or ""):find("%S") and "  *" or ""));
            end
            oList:SetSelection(nIndex-1);
            local sAction = sActive:gsub("^Before",""):gsub("^On","");
            local sArgs = oZone and (tArguments[sActive] or tArguments[sAction]) or "nPhaseID, oPlayer";
            oSignature:SetLabel(sActive.."("..sArgs..")");
            for i = #tSource.items, nCommon+1, -1 do
                tSource.docs[tSource.items[i].name] = nil;
                tSource.items[i] = nil;
            end
            for sParam in sArgs:gmatch("[%w_]+") do
                local sKind = ({o="object", n="number", t="table"})[sParam:sub(1,1)];
                tSource.items[#tSource.items+1] = {name=sParam, kind=sKind};
                tSource.docs[sParam] = {parameters={}, description="Parameter of "..sActive.."."};
            end
            local sHint = sActive:find("^Before") and "Return false to prevent the action." or "Runs after the action.";
            if (sActive == "OnSetup") then sHint = "Runs once before the first turn, after all objects are created.";
            elseif (sActive == "OnCreate") then sHint = "Runs when this instance is created.";
            elseif (sActive:find("^OnPhase")) then
                sHint = not oZone and "Phase callback for "..tTab.name or tTab.phase
                    and "Leave blank to use the General handler for this event." or "Applies unless a phase has its own handler.";
            end
            oHint:SetLabel(sHint);
            oHint:SetToolTip(sHint);
            if (oNotes) then oNotes:ChangeValue(tTab.notes); end
            oCode:SetText(tTab.draft[sKey] or "");
            oCode:EmptyUndoBuffer();
            d:Layout();
        end
        oBook:ChangeSelection((nInitial or 1)-1);
        selectEvent(nInitial or 1);
        oBook:Connect(wx.wxEVT_COMMAND_NOTEBOOK_PAGE_CHANGED, function(oEvent)
            selectEvent(oBook:GetSelection()+1);
            oEvent:Skip();
        end);
        oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function()
            if (oList:GetSelection() >= 0) then selectEvent(oBook:GetSelection()+1, oList:GetSelection()+1); end
        end);
        return function()
            capture();
            for i, tTab in ipairs(tTabs) do
                if (oNotes and #tTab.notes > 4096) then
                    oBook:ChangeSelection(i-1);
                    selectEvent(i);
                    oNotes:SetFocus();
                    wx.wxMessageBox("Phase notes must fit in 4096 bytes.", "Designer notes", wx.wxOK + wx.wxICON_WARNING, d);
                    return false;
                end
                for j, sName in ipairs(tTab.names) do
                    local sBody = tTab.draft[sName..tTab.suffix];
                    if (sBody and sBody:find("%S")) then
                        local fChunk, sError = load(sBody, "="..tTab.name.." / "..sName, "t", {});
                        if (not fChunk) then
                            oBook:ChangeSelection(i-1);
                            selectEvent(i,j);
                            wx.wxMessageBox(sError, "Check event code", wx.wxOK + wx.wxICON_WARNING, d);
                            return false;
                        end
                    end
                end
            end
            if (oZone) then
                oEvents.handlers(oZone, tDraft);
            else
                for _, tTab in ipairs(tTabs) do
                    tTab.phase.setNotes(tTab.notes);
                    oEvents.handlers(tTab.phase, tTab.draft);
                end
            end
            return true;
        end, fUnregister;
    end);
end

--[[!
@fqxn CFS.Windows.Architect.Events.phase
@desc Open the phase editor at the selected schedule entry.
@param any dParent Architect frame.
@param table tLayout Active layout.
@param number nIndex One-based phase index.
@ret boolean bApplied Whether edits were accepted.
!]]
function Events.phase(dParent, tLayout, nIndex)
    return editor(dParent, tLayout, nil, nIndex);
end

--[[!
@fqxn CFS.Windows.Architect.Events.edit
@pulsarlua function Events.edit
@desc Edit one placement's event bodies with gameplay autocomplete.
@param any dParent Architect frame.
@param table tLayout Active profile or table.
@param Zone oZone Selected placement.
@ret boolean bApplied Whether the draft was accepted.
!]]
function Events.edit(dParent, tLayout, oZone)
    return editor(dParent, tLayout, oZone);
end

--[[!
@fqxn CFS.Windows.Architect.Events.order
@pulsarlua function Events.order
@desc Reorder lifecycle callbacks across every area. Reset removes only the selected override.
@param any dParent Architect frame.
@param table tLayout Active layout.
@ret boolean bApplied Whether the draft was accepted.
!]]
function Events.order(dParent, tLayout)
    local oEvents = tLayout.events;
    local tDraft = oEvents.orders();
    local tObjects = oEvents.objects(tLayout.areas);
    local tLabels, tEvents, tPhases = {}, {"Default"}, {"All phases"};
    for _, t in ipairs(tObjects) do tLabels[t.object] = t.label; end
    for _, sName in ipairs(tCommon) do tEvents[#tEvents+1] = sName; end
    for i, oPhase in ipairs(tLayout.phases) do tPhases[i+1] = oPhase.getName(); end
    return dialog(dParent, "Event Order", function(d, oBody)
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oEvent = wx.wxChoice(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tEvents);
        local oPhase = wx.wxChoice(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tPhases);
        local oReset = wx.wxBitmapButton(d, wx.wxID_ANY, wx.wxBitmap(_Scripts.."/../Images/Controls/Architect/UseDefault.png", wx.wxBITMAP_TYPE_PNG));
        oReset:SetToolTip("Reset to Default - remove only this order");
        oReset:SetName("Reset to Default");
        oEvent:SetSelection(0);
        oPhase:SetSelection(0);
        oRow:Add(oEvent, 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 8);
        oRow:Add(oPhase, 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 8);
        oRow:Add(oReset, 0, wx.wxALIGN_CENTER_VERTICAL);
        oBody:Add(oRow, 0, wx.wxEXPAND + wx.wxALL, 10);
        local oInfo = wx.wxStaticText(d, wx.wxID_ANY, "");
        oBody:Add(oInfo, 0, wx.wxEXPAND + wx.wxLEFT, 10);
        local oList = wx.wxListBox(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {}, wx.wxLB_HSCROLL);
        oBody:Add(oList, 1, wx.wxEXPAND + wx.wxALL, 10);
        local sKey, tOrder, nDrag;
        --[[!
        @fqxn CFS.Windows.Architect.Events.order.refresh
        @desc Show the effective order including inherited entries.
        @ret void none No return value.
        !]]
        local function refresh()
            sKey = oEvent:GetStringSelection();
            local bPhase = sKey == "OnPhaseStart" or sKey == "OnPhaseEnd";
            oPhase:Enable(bPhase);
            if (not bPhase) then oPhase:SetSelection(0); end
            local oSelected = tLayout.phases[oPhase:GetSelection()];
            if (bPhase and oSelected) then sKey = sKey..":"..oEvents.phaseID(oSelected); end
            tOrder = oEvents.resolve(tObjects, tDraft, sKey);
            oList:Clear();
            for i, o in ipairs(tOrder) do oList:Append(i..".  "..tLabels[o]); end
            oReset:Enable(tDraft[sKey] ~= nil);
            local sFrom = tDraft[sKey] and "Custom order" or sKey == "Default" and "Layout order"
                or tDraft[oEvent:GetStringSelection()] and "Inherited from all phases" or "Inherited from Default";
            oInfo:SetLabel(sFrom.."     Drag objects into order. The first object runs first.");
        end
        refresh();
        oEvent:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, refresh);
        oPhase:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, refresh);
        oReset:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            tDraft[sKey] = nil;
            refresh();
        end);
        oList:Connect(wx.wxEVT_LEFT_DOWN, function(e)
            local n = oList:HitTest(e:GetPosition());
            if (n < 0) then e:Skip(); return; end
            nDrag = n+1;
            oList:SetFocus();
            oList:SetSelection(n);
            oList:CaptureMouse();
        end);
        oList:Connect(wx.wxEVT_MOUSE_CAPTURE_LOST, function() nDrag = nil; end);
        oList:Connect(wx.wxEVT_LEFT_UP, function(e)
            local nFrom = nDrag;
            if (not nFrom) then e:Skip(); return; end
            nDrag = nil;
            if (oList:HasCapture()) then oList:ReleaseMouse(); end
            local nTo = oList:HitTest(e:GetPosition())+1;
            if (tOrder[nTo] and nTo ~= nFrom) then
                table.insert(tOrder, nTo, table.remove(tOrder, nFrom));
                tDraft[sKey] = tOrder;
                refresh();
                oList:SetSelection(nTo-1);
            end
        end);
        return function()
            oEvents.orders(tDraft);
            return true;
        end;
    end);
end

return Events;
