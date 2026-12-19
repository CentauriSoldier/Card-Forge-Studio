--[[!
@fqxn CFS.Windows.Architect.Rules
@desc Edit global definitions, card assignments and resolver policies as one layout draft.
!]]
local wx = require("wx");
local Rules = require("Architect.Rules");
local Resolver = require("Architect.Resolver");
local Storage = require("Architect.Storage");
local Source = require("Windows.Architect.SourceEditor");
local Settings = require("Windows.EditorSettings");
local WindowState = require("Windows.WindowState");
local Editor = {};
local tTips = {
    Events="Choose a permanent event or add your own. The event body owns the return values. Card listeners run separately.",
    Abilities="Write the reusable function body. Declare inputs like amount:integer, bonus:number=0, ... in call order.",
    Cards="Add a row for each response. Pick a card and event, then choose an ability or write a handler. Use Up and Down to order responses.",
    Mappings="Read only the columns you select. Leave unrelated text unmapped. Validate to see issues by card and row.",
    Resolvers="Primary is permanent. Leave Parent blank for an independent resolver. A parent waits for its nested resolver.",
    Settings="The chain limit covers every branch of a single incident, even across different resolvers.",
};

local function title(sGroup,tRow,tCatalog)
    if (sGroup == "Settings") then return "Game defaults"; end
    if (tRow.Name) then return tRow.Name ~= "" and tRow.Name or "(unnamed)"; end
    local tSet = tCatalog[tRow.Set];
    local sName = tSet and tSet.name or "(missing set)";
    if (sGroup == "Cards") then sName = sName.." / "..tRow.Card; end
    return sName.." / "..tRow.Event..(tRow.Ability ~= "" and " / "..tRow.Ability or "");
end

--[[!
@fqxn CFS.Windows.Architect.Rules.show
@desc Open the editor. Save validates the draft and commits all pending layout changes.
@param any dParent Architect window.
@param table tLayout Active profile or shared table.
@ret boolean bSaved True after at least one successful save.
!]]
function Editor.show(dParent, tLayout, browser)
    local tCatalog = tLayout.session.catalog;
    local tRules = Rules.decode(tLayout.rules.saved);
    local indices,activeEvent = {},"OnPlay";
    local function responses(sGroup)
        if (not browser) then return tRules[sGroup]; end
        local rows={};
        indices={};
        local card=browser.current;
        if (card) then
            for i,row in ipairs(tRules.Cards) do
                if (row.Set==card.Set and row.Card==card.Card and row.Event==activeEvent) then
                    indices[#indices+1]=i;
                    rows[#rows+1]=row;
                end
            end
        end
        return rows;
    end
    local tSource = Source.completion(tLayout.session.env,tRules);
    if (browser) then
        tSource.items[#tSource.items+1]={name="this",kind="object"};
        tSource.docs.this={parameters={},description="The live card instance handling this event."};
    end
    local d = wx.wxDialog(dParent,wx.wxID_ANY,browser and "Card Editor" or "Card Rules and Abilities",wx.wxDefaultPosition,
        wx.wxSize(browser and 1340 or 1220,800),wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    d:SetMinSize(wx.wxSize(980,620));
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local oBook;
    if (not browser) then
        oBook=wx.wxNotebook(d,wx.wxID_ANY);
        for i,sGroup in ipairs(Rules.groups) do oBook:AddPage(wx.wxPanel(oBook,wx.wxID_ANY),sGroup,i==1); end
        oBook:SetMinSize(wx.wxSize(-1,34));
    end
    local oTip = wx.wxStaticText(d,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(700,24),wx.wxST_NO_AUTORESIZE);
    local oMain = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oLeft, oRight = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxVERTICAL);
    local oList = wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(browser and 235 or 245,browser and 58 or 170),{},wx.wxLB_HSCROLL);
    oLeft:Add(oList,browser and 0 or 1,wx.wxEXPAND);
    local oTools = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local function tool(sName,sHelp)
        local o = wx.wxButton(d,wx.wxID_ANY,sName,wx.wxDefaultPosition,wx.wxDefaultSize,wx.wxBU_EXACTFIT);
        o:SetToolTip(sHelp);
        oTools:Add(o,1,wx.wxRIGHT,3);
        return o;
    end
    local oAdd = tool(browser and "Add response" or "Add","Add a row to this group.");
    local oDelete = tool("Delete","Remove this row from the draft.");
    local oUp = tool("Up","Run the selected row earlier.");
    local oDown = tool("Down","Run the selected row later.");
    oLeft:Add(oTools,0,wx.wxEXPAND + wx.wxTOP,6);
    local dForm = wx.wxScrolledWindow(d,wx.wxID_ANY);
    dForm:SetScrollRate(0,12);
    dForm:SetMinSize(wx.wxSize(browser and 239 or 322,180));
    local oForm = wx.wxBoxSizer(wx.wxVERTICAL);
    dForm:SetSizer(oForm);
    local oSignature = wx.wxStaticText(d,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(260,24),wx.wxST_NO_AUTORESIZE);
    local oCode = wxstc.wxStyledTextCtrl(d,wx.wxID_ANY);
    oCode:SetMinSize(wx.wxSize(180,100));
    local tFind = Settings.findBar(d,function() return oCode; end);
    Settings.configure(oCode,"lua",tFind.focus);
    require("Autocomplete").Attach(oCode,false,tSource);
    local oBar,oTheme,oSize,fUnregister = Settings.bar(d,{oCode},tFind,tSource);
    local oReport = wx.wxTextCtrl(d,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(200,120),
        wx.wxTE_MULTILINE + wx.wxTE_READONLY);
    oRight:Add(oSignature,0,wx.wxEXPAND);
    oRight:Add(oCode,2,wx.wxEXPAND);
    oRight:Add(oReport,1,wx.wxEXPAND + wx.wxTOP,8);
    if (browser) then
        oLeft:Add(dForm,1,wx.wxEXPAND+wx.wxTOP,6);
        oReport:SetMinSize(wx.wxSize(180,78));
    end
    local oFooter = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oValidate = wx.wxButton(d,wx.wxID_ANY,"Validate");
    local oPreview = wx.wxButton(d,wx.wxID_ANY,"Preview Order");
    local oFilter = wx.wxChoice(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(180,-1),{});
    oFilter:SetToolTip("Choose the incident to preview. This does not execute scripts.");
    local oSave = wx.wxButton(d,wx.wxID_SAVE,"Save");
    oSave:SetToolTip("Check every rule and write all pending layout changes.");
    local oClose = wx.wxButton(d,wx.wxID_CANCEL,"Close");
    oFooter:Add(oValidate,0,wx.wxRIGHT,8);
    if (browser) then oFilter:Hide(); else oFooter:Add(oFilter,0,wx.wxRIGHT,6); end
    oFooter:Add(oPreview);
    oFooter:AddStretchSpacer();
    oFooter:Add(oSave,0,wx.wxRIGHT,8);
    oFooter:Add(oClose);
    oBody:Add(oBar,0,wx.wxEXPAND + wx.wxALL,8);
    if (oBook) then oBody:Add(oBook,0,wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT,8); end
    local eventBar=wx.wxWrapSizer(wx.wxHORIZONTAL,0);
    if (browser) then oBody:Add(eventBar,0,wx.wxEXPAND+wx.wxLEFT+wx.wxRIGHT,8); end
    oBody:Add(oTip,0,wx.wxEXPAND + wx.wxALL,8);
    oBody:Add(oMain,1,wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT,8);
    oBody:Add(oFooter,0,wx.wxEXPAND + wx.wxALL,8);
    d:SetSizer(oBody);
    local tSelections, tControls = {}, {};
    local sGroup, tActive, nIndex;
    local bLoading,bDirty,bSaved = false,false,false;
    local function report(sText)
        oReport:ChangeValue(sText);
        oReport:ShowPosition(0);
    end
    local function label(row)
        if (not browser) then return title(sGroup,row,tCatalog); end
        return row.Ability~="" and row.Ability.." ("..row.Args..")" or "Lua handler";
    end
    local function changed(onlyCard)
        if (bLoading) then return; end
        bDirty = true;
        oSave:Enable(true);
        if (tActive and not onlyCard) then
            if (browser and not indices[nIndex+1]) then
                table.insert(tRules.Cards,tActive);
                indices[nIndex+1]=#tRules.Cards;
                oList:Append(label(tActive));
                oList:SetSelection(nIndex);
                oDelete:Enable(true);
                oAdd:Enable(true);
            end
            oList:SetString(nIndex,label(tActive));
        end
        if (browser) then browser.mark(activeEvent); end
        report("Draft changed. Validate before saving.");
    end
    local function signature()
        local sText = "No script for this row";
        if (tActive and tActive.Code) then
            local tDef = tActive;
            if (sGroup == "Cards") then
                for _, tEvent in ipairs(tRules.Events) do if (tEvent.Name == tActive.Event) then tDef = tEvent; end end
            end
            local params=tDef.Params or "";
            if (sGroup=="Cards" or sGroup=="Events") then
                local ok,names=pcall(Rules.eventSignature,params);
                params=ok and table.concat(names,", ") or "this, "..params;
            end
            sText = (tDef.Name or tActive.Event).."("..params..")";
            if (tDef.Returns and tDef.Returns ~= "") then sText = sText.." -> "..tDef.Returns; end
        end
        if (tActive and sGroup == "Cards") then
            for _, tAbility in ipairs(tRules.Abilities) do
                if (tAbility.Name == tActive.Ability) then
                    tControls.Args.widget:SetToolTip(tAbility.Name.."("..tAbility.Params..")\n"..tAbility.Description);
                    sText = sText.."   /   "..tAbility.Name.."("..tAbility.Params..")";
                end
            end
        end
        oSignature:SetLabel(sText);
        oSignature:SetToolTip(sText);
    end
    local function filter()
        local sOld = oFilter:GetStringSelection();
        oFilter:Clear();
        for _, tEvent in ipairs(tRules.Events) do oFilter:Append(tEvent.Name); end
        if (not oFilter:SetStringSelection(sOld)) then oFilter:SetStringSelection("OnPlay"); end
    end
    local function choices(tField)
        local vSource = tField[3];
        if (type(vSource) == "table") then return vSource; end
        local tValues = {};
        if (vSource == "Destinations") then
            table.insert(tValues,"");
            for _, t in ipairs(tLayout.events.objects(tLayout.areas)) do table.insert(tValues,t.label); end
        elseif (vSource == "Sets") then
            for _, tSet in ipairs(tCatalog) do table.insert(tValues,tSet.id); end
        elseif (vSource == "Columns" or vSource == "Names") then
            local tSet = tCatalog[tActive.Set];
            if (tSet and vSource == "Columns") then return tSet.headers; end
            if (tSet) then
                for _, t in ipairs(tSet.rows) do
                    if (t[tSet.key] and t[tSet.key]:find("%S")) then table.insert(tValues,t[tSet.key]); end
                end
            end
        else
            if (vSource == "Delivery") then
                if (sGroup == "Cards") then table.insert(tValues,"Inherit"); end
                table.insert(tValues,"Immediate");
            elseif (vSource == "Parents" or vSource == "Abilities") then table.insert(tValues,""); end
            for _,tRow in ipairs(tRules[vSource] or tRules.Resolvers) do
                if (tRow ~= tActive) then table.insert(tValues,tRow.Name); end
            end
        end
        return tValues;
    end
    local function fill(tControl)
        local tField, o = tControl.field,tControl.widget;
        local sValue = tActive[tField[1]];
        if (not tField[3]) then o:ChangeValue(sValue); return; end
        local tValues = choices(tField);
        tControl.values = tValues;
        o:Clear();
        local nSelected;
        for i,s in ipairs(tValues) do
            local sLabel = s;
            if (s == "") then
                if (tField[1] == "Destination") then sLabel = sGroup == "Events" and "(No move)" or "(Use event)";
                elseif (tField[1] == "Parent") then sLabel = "(Independent)";
                else sLabel = "(Code only)"; end
            elseif (tField[1] == "Set") then sLabel = tCatalog[s].name; end
            o:Append(sLabel);
            if (sValue == s) then nSelected = i-1; end
        end
        if (not nSelected) then
            nSelected = #tValues;
            o:Append(sValue == "" and "(Select)" or "(Missing) "..sValue);
        end
        o:SetSelection(nSelected);
    end
    local function show(i)
        bLoading = true;
        nIndex = i;
        tSelections[sGroup] = i;
        local rows=responses(sGroup);
        tActive = rows[i+1];
        if (tActive) then oList:SetSelection(i); end
        local bFixed = tActive and Rules.fixed(sGroup,tActive);
        oDelete:Enable(tActive ~= nil and not bFixed);
        oAdd:Enable(sGroup ~= "Settings" and (not browser or tActive~=nil));
        if (browser and not tActive and browser.current) then
            nIndex=0;
            tActive=Rules.row("Cards");
            tActive.Set,tActive.Card,tActive.Event=browser.current.Set,browser.current.Card,activeEvent;
        end
        local bOrder = sGroup == "Cards" or sGroup == "Mappings";
        oUp:Enable(bOrder and i > 0);
        oDown:Enable(bOrder and i >= 0 and i+1 < #rows);
        for sKey,t in pairs(tControls) do
            if (tActive) then fill(t);
            elseif (t.field[3]) then t.widget:Clear();
            else t.widget:ChangeValue(""); end
            t.widget:Enable(tActive ~= nil and not (bFixed and (sKey == "Name" or sKey == "Params")));
        end
        dForm:Scroll(0,0);
        local bCode = tActive and tActive.Code ~= nil;
        oCode:SetReadOnly(false);
        oCode:SetText(bCode and tActive.Code or "");
        oCode:EmptyUndoBuffer();
        oCode:SetReadOnly(not bCode);
        oCode:Show(not not bCode);
        signature();
        if (tActive and (sGroup == "Cards" or sGroup == "Events")) then
            oFilter:SetStringSelection(tActive.Event or tActive.Name);
        end
        d:Layout();
        bLoading = false;
    end
    local function refresh(i)
        local tList = responses(sGroup);
        oList:Clear();
        for _, tRow in ipairs(tList) do oList:Append(label(tRow)); end
        show(math.min(#tList-1,math.max(0,i or tSelections[sGroup] or 0)));
    end
    local function group()
        sGroup = browser and "Cards" or Rules.groups[oBook:GetSelection()+1];
        oTip:SetLabel(browser and "Choose an event, then type a handler or select an ability. An asterisk marks a response." or tTips[sGroup]);
        oTip:SetToolTip(oTip:GetLabel());
        oForm:Clear(true);
        tControls = {};
        for index=browser and 4 or 1,#Rules.fields[sGroup] do
            local tField=Rules.fields[sGroup][index];
            local sKey = tField[1];
            local o = tField[3] and wx.wxChoice(dForm,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxDefaultSize,{})
                or wx.wxTextCtrl(dForm,wx.wxID_ANY,"");
            o:SetMinSize(wx.wxSize(180,-1));
            o:SetName(tField[2]);
            local tControl = {field=tField, widget=o};
            tControls[sKey] = tControl;
            local oLabel = wx.wxStaticText(dForm,wx.wxID_ANY,tField[2]);
            if (tField[4]) then o:SetToolTip(tField[4]); oLabel:SetToolTip(tField[4]); end
            oForm:Add(oLabel,0,wx.wxBOTTOM,3);
            oForm:Add(o,0,wx.wxEXPAND + wx.wxRIGHT + wx.wxBOTTOM,9);
            o:Connect(tField[3] and wx.wxEVT_COMMAND_CHOICE_SELECTED or wx.wxEVT_COMMAND_TEXT_UPDATED,function()
                if (bLoading or not tActive or tControls[sKey] ~= tControl) then return; end
                if (tField[3]) then
                    tActive[sKey] = tControl.values[o:GetSelection()+1] or tActive[sKey];
                else tActive[sKey] = o:GetValue(); end
                if (sKey == "Set") then
                    for _, t in pairs(tControls) do
                        if (t.field[3] == "Names" or t.field[3] == "Columns") then fill(t); end
                    end
                end
                if (sKey == "Name" and sGroup == "Events") then filter(); end
                if (sKey == "Event") then oFilter:SetStringSelection(tActive.Event); end
                signature();
                changed();
            end);
        end
        dForm:FitInside();
        refresh();
        report(browser and "Changes stay in this draft while switching cards. Save writes the entire layout." or tActive and "Validate checks all tabs and mapped card data. Save writes the entire layout."
            or "Click Add to create the first row.");
    end
    if (browser) then
        browser.attach(d,oMain,eventBar,tLayout,tRules,function(name)
            activeEvent=name or activeEvent;
            if (sGroup) then
                oFilter:SetStringSelection(activeEvent);
                refresh(0);
                browser.mark(activeEvent);
            end
        end,function() changed(true); end);
    else
        oBook:Connect(wx.wxEVT_COMMAND_NOTEBOOK_PAGE_CHANGED,function(oEvent) group(); oEvent:Skip(); end);
    end
    oMain:Add(oLeft,0,wx.wxEXPAND + wx.wxRIGHT,10);
    if (not browser) then oMain:Add(dForm,0,wx.wxEXPAND + wx.wxRIGHT,10); end
    oMain:Add(oRight,1,wx.wxEXPAND);
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,function() show(oList:GetSelection()); end);
    oCode:Connect(wxstc.wxEVT_STC_CHANGE,function()
        if (not bLoading and tActive and tActive.Code) then tActive.Code = oCode:GetText(); changed(); end
    end);
    oAdd:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function()
        local tList = tRules[sGroup];
        local tRow = Rules.row(sGroup);
        if (tRow.Name) then
            local sName = wx.wxGetTextFromUser("Enter a unique Lua name.", "Add "..sGroup, "", d):trim();
            if (sName == "") then return; end
            for _, t in ipairs(tList) do
                if (t.Name == sName) then report("That name already exists."); return; end
            end
            tRow.Name = sName;
        elseif (tRow.Set) then
            tRow.Set = tActive and tActive.Set or tCatalog[1] and tCatalog[1].id or "";
            if (sGroup == "Cards" and tActive) then tRow.Card,tRow.Event = tActive.Card,tActive.Event; end
        end
        if (browser) then
            if (not browser.current) then return; end
            tRow.Set,tRow.Card,tRow.Event=browser.current.Set,browser.current.Card,activeEvent;
        end
        tList[#tList+1] = tRow;
        filter();
        refresh(#responses(sGroup)-1);
        changed();
    end);
    oDelete:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function()
        if (not tActive or Rules.fixed(sGroup,tActive)) then return; end
        if (wx.wxMessageBox("Remove "..title(sGroup,tActive,tCatalog).." from this draft?", "Remove rule",
            wx.wxYES_NO + wx.wxNO_DEFAULT + wx.wxICON_QUESTION,d) ~= wx.wxYES) then return; end
        table.remove(tRules[sGroup],browser and indices[nIndex+1] or nIndex+1);
        filter();
        refresh(nIndex);
        changed(true);
    end);
    for nStep,oButton in pairs({[-1]=oUp,[1]=oDown}) do
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function()
            local i,j = nIndex+1,nIndex+1+nStep;
            local tList = tRules[sGroup];
            local nextIndex=j-1;
            if (browser) then i,j=indices[i],indices[j]; end
            if (not tList[i] or not tList[j]) then return; end
            tList[i],tList[j] = tList[j],tList[i];
            refresh(nextIndex);
            changed();
        end);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Rules.validate
    @desc Report the source of every binding error before writing any rules.
    @ret table|nil tBindings Effective manual and mapped rows when validation passes.
    !]]
    local function validate()
        local tErrors,tBindings = Rules.check(tRules,tCatalog,tLayout);
        if (#tErrors > 0) then
            report(#tErrors.." issues found\n"..table.concat(tErrors,"\n"));
            return;
        end
        local tLines = {"Checks passed. "..#tBindings.." card responses. Lua was checked without running it."};
        for _,t in ipairs(tBindings) do table.insert(tLines,t.Origin.."   "..t.Label); end
        report(table.concat(tLines,"\n"));
        return tBindings;
    end
    oValidate:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function() validate(); end);
    oPreview:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function()
        local tBindings = validate();
        if (not tBindings) then return; end
        local sEvent = oFilter:GetStringSelection();
        local tItems = {};
        for _, t in ipairs(tBindings) do
            if (t.Event == sEvent and (not browser or browser.current and browser.current.Set==t.Set and browser.current.Card==t.Card)) then table.insert(tItems,t); end
        end
        local tLines = Resolver.preview(tRules.Resolvers,tItems,tonumber(tRules.Settings[1].Chain));
        report(sEvent.."   /   "..#tItems.." candidate responses\nAssumes all conditions pass. No Lua runs. Each root resolves independently.\n\n"..table.concat(tLines,"\n"));
    end);

    --[[!
    @fqxn CFS.Windows.Architect.Rules.save
    @desc Restore the old rules on a layout write failure and keep the draft open.
    @ret boolean bOK Whether the layout was saved.
    !]]
    local function save()
        if (not validate()) then return false; end
        local tPrevious = tLayout.rules.saved;
        local bOK,sError = pcall(function()
            tLayout.rules.saved = Rules.encode(tRules);
            tLayout.save();
        end);
        if (not bOK) then
            tLayout.rules.saved = tPrevious;
            report("Layout was not saved. "..tostring(sError));
            return false;
        end
        bSaved,bDirty = true,false;
        oSave:Enable(false);
        report("Layout saved. Reopen other script editors to refresh their suggestions.");
        return true;
    end
    local function close()
        if (bDirty) then
            local nAnswer = wx.wxMessageBox("Save changes to card rules before closing?", "Card Rules and Abilities",
                wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION,d);
            if (nAnswer == wx.wxCANCEL or (nAnswer == wx.wxYES and not save())) then return false; end
        end
        d:EndModal(wx.wxID_CANCEL);
        return true;
    end
    oSave:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function() save(); end);
    d:Connect(wx.wxID_CANCEL,wx.wxEVT_COMMAND_BUTTON_CLICKED,close);
    d:Connect(wx.wxEVT_CLOSE_WINDOW,function(oEvent)
        if (not close() and oEvent:CanVeto()) then oEvent:Veto(); end
    end);
    d:Connect(wx.wxEVT_CHAR_HOOK,function(oEvent)
        if (CFS.Keybinds.Matches("Script Editor","Save",oEvent)) then save(); else oEvent:Skip(); end
    end);
    filter();
    group();
    oSave:Enable(false);
    d:CentreOnParent();
    local key=browser and "ArchitectCardEditor" or "ArchitectRules";
    WindowState.register(key,{savePosition=true,saveSize=true,saveVisible=false});
    local oState = WindowState.bind(d,key);
    WindowState.showModal(d);
    if (browser) then browser.close(); end
    oState.close();
    if (fUnregister) then fUnregister(); end
    d:Destroy();
    return bSaved;
end

return Editor;
