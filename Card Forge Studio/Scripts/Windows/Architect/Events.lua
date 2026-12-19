--[[!
@fqxn CFS.Windows.Architect.Events
@desc Edit object callbacks and cross-profile execution order without executing scripts.
!]]
local wx = require("wx");
local WindowState = require("Windows.WindowState");
local Source = require("Windows.Architect.SourceEditor");
local Events = {};
local tClockHints = {
    OnTick = "Runs once per clock tick, even when one tick advances several game seconds.",
    OnSecond = "Runs for each game second crossed. Time jump settings can combine or skip repeated events.",
    OnMinute = "Runs when a new game minute begins, using the calendar's seconds per minute.",
    OnHour = "Runs at the start of each game hour, even when hours are hidden on the clock.",
    OnDay = "Runs when the clock rolls over to the next day, including the first day of a new month.",
    OnWeek = "Runs when a new game week begins. A week can span two months.",
    OnMonth = "Runs on the first day of a new month, after the previous month's final day or leap day.",
    OnYear = "Runs when the calendar reaches the first day of a new game year.",
    OnCentury = "Runs when a new century begins, using the calendar's years per century.",
    OnMillennium = "Runs when a new millennium begins, using the calendar's centuries per millennium.",
    OnStart = "Runs when the game clock starts. Use OnResume when a paused clock continues.",
    OnPause = "Runs when the clock enters a paused state. Hiding the clock alone does not pause it.",
    OnResume = "Runs when a paused clock continues from its current game time.",
    OnReset = "Runs when the clock returns to the configured starting date and time.",
    OnSpeedChanged = "Runs when the amount of game time advanced per real second changes.",
    OnTimeSet = "Runs when a script sets the date or time directly. Skipped intervals do not fire.",
    OnAdvance = "Runs after a time advance. Use interval events to react to individual boundaries crossed.",
    OnAlarm = "Runs when a scheduled alarm reaches its target time, including each repeat.",
    OnTimerExpired = "Runs when a countdown reaches zero on its selected game-time or real-time clock.",
};
local tCommon = {"OnCreate", "OnSetup", "OnPhaseStart", "OnPhaseEnd", "OnTurnStart", "OnTurnEnd"};
local tArguments = {
    OnCreate="this", OnSetup="this", OnPhaseStart="this, nPhaseID, oPlayer",
    OnPhaseEnd="this, nPhaseID, oPlayer", OnTurnStart="this, oPlayer", OnTurnEnd="this, oPlayer",
    Draw="this, oPlayer, tCards", Shuffle="this, oPlayer", Search="this, oPlayer, tCriteria",
    Stack="this, oPlayer, oCard, oTarget",
    Place="this, oPlayer, tCards, oSource", Remove="this, oPlayer, tCards, oDestination",
    BeforePoolRoll="this, oPlayer, oRoll", OnRerollRequired="this, oRoll, tDice",
    OnRollComplete="this, oRoll, tResult", OnRollCancelled="this, oRoll", OnReturnToPool="this, oDie",
    Empty="this", Full="this", Roll="this, oPlayer, nFace", Reveal="this, tPlayers",
    Select="this, oPlayer, tCards", Discard="this, oPlayer, tCards",
};
local tPile = {"BeforePlace","OnPlace","BeforeRemove","OnRemove","OnEmpty","OnFull"};
local tExtra = {
    PlayArea={"BeforeStack","OnStack"},
    Deck={"BeforeDraw","OnDraw","BeforeShuffle","OnShuffle","BeforeSearch","OnSearch"},
    Discard={"BeforeDiscard","OnDiscard","BeforeSearch","OnSearch"},
    Fan={"BeforeSelect","OnSelect","OnReveal"}, Hand={"BeforeSelect","OnSelect","OnReveal","OnDiscard"},
    Die={"BeforeRoll","OnRoll","OnReturnToPool"},
    DicePool={"BeforePoolRoll","OnRerollRequired","OnRollComplete","OnRollCancelled","OnReturnToPool"},
};

--[[!
@fqxn CFS.Windows.Architect.Events.dialog
@desc Host a modal editor. Use standard OK and Cancel when the builder supplies an apply callback.
@param any dParent Architect frame.
@param string sTitle Window title.
@param function fBuild Populate the dialog and optionally return an apply callback and cleanup.
@param string sState Optional window settings key for a script editor.
@ret boolean bApplied Whether changes were accepted or saved.
!]]
local function dialog(dParent, sTitle, fBuild, sState)
    local d = wx.wxDialog(dParent, wx.wxID_ANY, sTitle, wx.wxDefaultPosition,
        wx.wxSize(920,620), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    d:SetMinSize(wx.wxSize(680,440));
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local fApply, fCleanup = fBuild(d, oBody);
    if (fApply) then
        local oButtons = d:CreateButtonSizer(wx.wxOK + wx.wxCANCEL);
        oBody:Add(oButtons, 0, wx.wxEXPAND + wx.wxALL, 10);
        d:Connect(wx.wxID_OK, wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            if (fApply()) then d:EndModal(wx.wxID_OK); end
        end);
    end
    d:SetSizer(oBody);
    d:CentreOnParent();
    local oState;
    if (sState) then
        WindowState.register(sState, {savePosition=true, saveSize=true, saveVisible=false});
        oState = WindowState.bind(d, sState);
    end
    local bOK = WindowState.showModal(d) == wx.wxID_OK;
    if (oState) then oState.close(); end
    if (fCleanup) then fCleanup(); end
    d:Destroy();
    return bOK;
end

--[[!
@fqxn CFS.Windows.Architect.Events.editor
@desc Share one code control across ordered phase tabs and the object's general events.
@param any dParent Architect frame.
@param table tLayout Current area.
@param boolean bClock Open the game-wide clock settings and events.
@param any oZone Optional placement. Omit to edit the phases themselves.
@param number nInitial One-based phase index for the phase editor.
@ret boolean bApplied Whether the drafts were accepted.
!]]
local function editor(dParent, tLayout, oZone, nInitial, bClock)
    local oEvents = tLayout.events;
    local sTitle = bClock and "Time and Calendar" or oZone and "Edit Code - "..tLayout.profile.getName().." / "..oZone.getName() or "Phase Editor";
    return dialog(dParent, sTitle, function(d, oBody)
        d:SetSize(wx.wxSize(1080,720));
        d:SetMinSize(wx.wxSize(880,520));
        local Rules = require("Architect.Rules");
        local tRules = Rules.decode(tLayout.rules.saved);
        local tCustom = {};
        local tSource = Source.completion(tLayout.session.env, tRules);
        local tTabs, tDraft = {}, oZone and oEvents.handlers(oZone);
        local tClock = bClock and require("Windows.Architect.Clock").build(d, oBody, oZone);
        local dEditor = tClock and tClock.panel or d;
        local oEditor = tClock and tClock.body or oBody;
        local oBook = not bClock and wx.wxNotebook(d, wx.wxID_ANY);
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

        if (bClock) then
            tTabs[1] = {names=oZone.callbacks(), name="Events", index=1, draft=tDraft, suffix=""};
        elseif (oZone) then
            local sKind = tLayout.dice[oZone] and "Die" or tLayout.kinds[oZone] or "Zone";
            local tNames = {};
            for _, sName in ipairs(tCommon) do tNames[#tNames+1] = sName; end
            if (sKind ~= "Die" and sKind ~= "DicePool" and sKind ~= "DMZ") then
                for _, sName in ipairs(tPile) do tNames[#tNames+1] = sName; end
            end
            for _, sName in ipairs(tExtra[sKind] or {}) do tNames[#tNames+1] = sName; end
            for _, tEvent in ipairs(tRules.Events) do
                if (not Rules.fixed("Events", tEvent)) then
                    tNames[#tNames+1] = tEvent.Name;
                    tCustom[tEvent.Name] = tEvent;
                end
            end
            addTab("General", sKind.." events for this object", tNames);
        end
        for _, oPhase in ipairs(tLayout.phases) do
            local sID = tostring(oEvents.phaseID(oPhase));
            local sName = "PhaseID.ID"..sID;
            local sTiming = oPhase.isSetup() and "Once before the first turn" or "In turns that include this phase";
            -- Keep old phase bodies accessible until their author clears them.
            local bSaved = oZone and not bClock and ((tDraft["OnPhaseStart:"..sID] or ""):find("%S")
                or (tDraft["OnPhaseEnd:"..sID] or ""):find("%S"));
            if (not oZone or bSaved) then
                addTab(oPhase.getName(), sTiming.."   /   "..sName, tPhaseEvents, oPhase);
            end
            if (not tSource.docs[sName]) then tSource.items[#tSource.items+1] = {name=sName, kind="number"}; end
            tSource.docs[sName] = {parameters={}, description="Phase ID "..sID.." for "..oPhase.getName().."."};
        end
        local nCommon = #tSource.items;
        local oSplit = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oList = wx.wxListBox(dEditor, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(176,-1));
        local oRight = wx.wxBoxSizer(wx.wxVERTICAL);
        local oSignature = wx.wxStaticText(dEditor, wx.wxID_ANY, "");
        local oHint = wx.wxStaticText(dEditor, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(360,-1));
        local oCode = wxstc.wxStyledTextCtrl(dEditor, wx.wxID_ANY);
        local EditorSettings = require("Windows.EditorSettings");
        local tFind = EditorSettings.findBar(dEditor, function() return oCode; end);
        EditorSettings.configure(oCode, "lua", tFind.focus);
        require("Autocomplete").Attach(oCode, false, tSource);
        local oBar, oTheme, oSize, fUnregister = EditorSettings.bar(dEditor, {oCode}, tFind, tSource);
        oEditor:Add(oBar, 0, wx.wxEXPAND + wx.wxALL, 10);
        if (oBook) then oEditor:Add(oBook, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 10); end
        oRight:Add(oSignature, 0, wx.wxEXPAND + wx.wxBOTTOM, 6);
        oRight:Add(oHint, 0, wx.wxEXPAND + wx.wxBOTTOM, 8);
        oRight:Add(oCode, 1, wx.wxEXPAND);
        oSplit:Add(oList, 0, wx.wxEXPAND + wx.wxRIGHT, 10);
        oSplit:Add(oRight, 1, wx.wxEXPAND);
        oEditor:Add(oSplit, 1, wx.wxEXPAND + wx.wxALL, 10);
        local oNotes;
        if (not oZone) then
            oNotes = wx.wxTextCtrl(d, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(-1,80), wx.wxTE_MULTILINE);
            oBody:Add(wx.wxStaticText(d, wx.wxID_ANY, "Designer notes"), 0, wx.wxLEFT, 10);
            oBody:Add(oNotes, 0, wx.wxEXPAND + wx.wxALL, 10);
        end
        local tActive, sKey;
        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.capture
        @desc Keep the current draft in memory across tab changes.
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
            local sArgs = bClock and "this, tTime, tEvent" or oZone and (tArguments[sActive] or tArguments[sAction]) or "this, nPhaseID, oPlayer";
            if (tCustom[sActive]) then
                local tParams = Rules.signature(tCustom[sActive].Params);
                table.insert(tParams, 1, "this");
                sArgs = table.concat(tParams, ", ");
            end
            local sSignature = sActive.."("..sArgs..")";
            if (bClock) then
                sSignature = sSignature.."    tTime holds the game date and time. tEvent holds details of this clock event.";
                oSignature:SetToolTip(sSignature);
            end
            oSignature:SetLabel(sSignature);
            for i = #tSource.items, nCommon+1, -1 do
                tSource.docs[tSource.items[i].name] = nil;
                tSource.items[i] = nil;
            end
            for sParam in sArgs:gmatch("[%w_]+") do
                local sKind = sParam=="this" and "object" or ({o="object", n="number", t="table"})[sParam:sub(1,1)];
                tSource.items[#tSource.items+1] = {name=sParam, kind=sKind or "value"};
                tSource.docs[sParam] = {parameters={}, description=sParam=="this" and "The live instance handling this event." or "Parameter of "..sActive.."."};
            end
            local sHelp;
            local sHint = sActive:find("^Before") and "Return false to prevent the action." or "Runs after the action.";
            if (sActive == "BeforePoolRoll") then sHint = "Return false to decline this roll before any dice are thrown.";
            elseif (sActive == "OnRerollRequired") then sHint = "Only the listed dice need another throw. Valid results stay in this roll.";
            elseif (sActive == "OnRollComplete") then sHint = "Runs once with the final values and total, before temporary dice are released.";
            elseif (sActive == "OnRollCancelled") then sHint = "The roll ended without a result. Completion will not fire.";
            elseif (sActive == "OnReturnToPool") then sHint = "A die returned home manually or after its delay. Its result stays visible.";
            elseif (sActive == "OnSetup") then sHint = "Runs once before the first turn, after all objects are created.";
            elseif (sActive == "OnCreate") then sHint = "Runs when this instance is created.";
            elseif (sActive == "OnPhaseStart" or sActive == "OnPhaseEnd") then
                local sOrder = "Planned order for "..sActive..":\n1. Engine Scripts > Game for every phase.\n"
                    .."2. The current phase's own handler.\n3. Each object in Edit > Event Order.\n\n";
                if (not oZone) then
                    sHint = "For this phase only. Runs after the global handler and before the objects.";
                    sHelp = sOrder.."This code belongs to the "..tTab.name.." phase. It runs once each time this phase reaches this event.";
                elseif (tTab.phase) then
                    sHint = "For this object in this phase only. Leave blank to use General.";
                    sHelp = sOrder.."For "..tTab.name..", code here replaces this object's General "..sActive
                        ..".\nClear it to use General again. The phase's own handler still runs.";
                else
                    sHint = "Use nPhaseID to respond to a particular phase for this object.";
                    sHelp = sOrder.."Only this object uses this code. If a saved phase tab contains a matching "
                        ..sActive.." handler, that one runs instead.";
                end
            end
            if (tCustom[sActive]) then
                sHint = tCustom[sActive].Description;
                sHelp = "This object responds to the custom event. Set its order in Edit > Event Order.";
            end
            if (oZone and tLayout.kinds[oZone] ~= "Discard" and not bClock) then
                if (sActive == "OnEmpty") then sHint = "Fires once when the count falls to or below Minimum Cards. Set -1 to disable.";
                elseif (sActive == "OnFull") then sHint = "Fires once when the count rises to or above Maximum Cards. Set -1 to disable."; end
            end
            if (bClock) then sHint = tClockHints[sActive]; end
            oHint:SetLabel(sHint);
            oHint:SetToolTip(sHelp or sHint);
            if (not bClock) then oSignature:SetToolTip(sHelp or sHint); end
            if (oNotes) then oNotes:ChangeValue(tTab.notes); end
            oCode:SetText(tTab.draft[sKey] or "");
            oCode:EmptyUndoBuffer();
            d:Layout();
        end
        if (oBook) then oBook:ChangeSelection((nInitial or 1)-1); end
        selectEvent(nInitial or 1);
        if (oBook) then
            oBook:Connect(wx.wxEVT_COMMAND_NOTEBOOK_PAGE_CHANGED, function(oEvent)
                selectEvent(oBook:GetSelection()+1);
                oEvent:Skip();
            end);
        end
        oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function()
            if (oList:GetSelection() >= 0) then selectEvent(oBook and oBook:GetSelection()+1 or 1, oList:GetSelection()+1); end
        end);
        local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oSave = wx.wxButton(d, wx.wxID_SAVE, "Save");
        local oClose = wx.wxButton(d, wx.wxID_CANCEL, "Close");
        oButtons:Add(wx.wxStaticText(d, wx.wxID_ANY, "Save writes all pending layout changes."), 0, wx.wxALIGN_CENTER_VERTICAL);
        oButtons:AddStretchSpacer(1);
        oButtons:Add(oSave, 0, wx.wxALL, 4);
        oButtons:Add(oClose, 0, wx.wxALL, 4);
        oBody:Add(oButtons, 0, wx.wxEXPAND + wx.wxALL, 6);
        local bSaved = false;

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.refresh
        @desc Compare every callback and note with the last accepted layout values.
        @ret boolean bDirty Whether this editor has outstanding edits.
        !]]
        local function refresh()
            local bDirty = tClock and tClock.dirty() or false;
            for _, tTab in ipairs(tTabs) do
                if (oNotes and (tTab == tActive and oNotes:GetValue() or tTab.notes) ~= tTab.originalNotes) then
                    bDirty = true;
                end
                for _, sName in ipairs(tTab.names) do
                    local sEvent = sName..tTab.suffix;
                    local sText = tTab == tActive and sEvent == sKey and oCode:GetText() or tTab.draft[sEvent] or "";
                    if ((sText:find("%S") and sText or "") ~= (tTab.original[sEvent] or "")) then bDirty = true; end
                end
            end
            oSave:Enable(bDirty);
            return bDirty;
        end

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.snapshot
        @desc Keep a separate baseline for comparison and recovery after a failed layout save.
        @ret void none No return value.
        !]]
        local function snapshot()
            local tOriginal = oZone and oEvents.handlers(oZone);
            for _, tTab in ipairs(tTabs) do
                tTab.original = tOriginal or oEvents.handlers(tTab.phase);
                tTab.originalNotes = tTab.notes;
            end
            if (tClock) then tClock.snapshot(); end
            refresh();
        end
        snapshot();
        if (tClock) then tClock.onChange = refresh; end
        oCode:Connect(wxstc.wxEVT_STC_CHANGE, refresh);
        if (oNotes) then oNotes:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, refresh); end

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.apply
        @desc Install the drafts or restore the previous handlers and notes.
        @param boolean bRestore Restore the last snapshot.
        @ret void none No return value.
        !]]
        local function apply(bRestore)
            if (tClock) then tClock.apply(bRestore); end
            if (oZone) then
                oEvents.handlers(oZone, bRestore and tTabs[1].original or tDraft);
            else
                for _, tTab in ipairs(tTabs) do
                    tTab.phase.setNotes(bRestore and tTab.originalNotes or tTab.notes);
                    oEvents.handlers(tTab.phase, bRestore and tTab.original or tTab.draft);
                end
            end
        end

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.save
        @desc Check all tabs and save through the current layout. Retain edits on failure.
        @ret boolean bOK Whether no unsaved editor changes remain.
        !]]
        local function save()
            if (not refresh()) then return true; end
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
                            if (tClock) then tClock.showEvents(); else oBook:ChangeSelection(i-1); end
                            selectEvent(i,j);
                            wx.wxMessageBox(sError, "Check event code", wx.wxOK + wx.wxICON_WARNING, d);
                            return false;
                        end
                    end
                end
            end
            local bOK, sError = pcall(function()
                apply(false);
                tLayout.save();
            end);
            if (not bOK) then
                apply(true);
                wx.wxMessageBox(tostring(sError), "Cannot save layout", wx.wxOK + wx.wxICON_ERROR, d);
                return false;
            end
            bSaved = true;
            snapshot();
            return true;
        end

        --[[!
        @fqxn CFS.Windows.Architect.Events.editor.close
        @desc Offer to save, discard only unsaved edits or continue editing.
        @ret boolean bClosed Whether the editor closed.
        !]]
        local function close()
            if (refresh()) then
                local nAnswer = wx.wxMessageBox("Save changes to the layout? No discards unsaved editor changes.",
                    sTitle, wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION, d);
                if (nAnswer == wx.wxCANCEL or (nAnswer == wx.wxYES and not save())) then return false; end
            end
            d:EndModal(bSaved and wx.wxID_OK or wx.wxID_CANCEL);
            return true;
        end
        oSave:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, save);
        d:Connect(wx.wxEVT_CHAR_HOOK, function(oEvent)
            if (CFS.Keybinds.Matches("Script Editor", "Save", oEvent)) then save();
            else oEvent:Skip(); end
        end);
        d:Connect(wx.wxID_CANCEL, wx.wxEVT_COMMAND_BUTTON_CLICKED, close);
        d:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
            if (not close() and oEvent:CanVeto()) then oEvent:Veto(); end
        end);
        return nil, function()
            if (tClock) then tClock.stop(); end
            if (fUnregister) then fUnregister(); end
        end;
    end, bClock and "ArchitectClockEditor" or oZone and "ArchitectObjectEditor" or "ArchitectPhaseEditor");
end

--[[!
@fqxn CFS.Windows.Architect.Events.clock
@desc Edit global clock settings and callbacks together.
@param any dParent Architect window.
@param table tLayout Current layout.
@ret boolean bSaved Whether the layout was saved.
!]]
function Events.clock(dParent, tLayout)
    return editor(dParent, tLayout, tLayout.clock, nil, true);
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
    local Rules = require("Architect.Rules");
    for _, tEvent in ipairs(Rules.decode(tLayout.rules.saved).Events) do
        if (not Rules.fixed("Events", tEvent)) then tEvents[#tEvents+1] = tEvent.Name; end
    end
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
