--[[!
@fqxn CFS.Windows.Architect.Access
@desc Edits a detached permission draft, its targeting grants and optional card spread.
!]]
local wx = require("wx");
local Access = {};
local WindowState = require("Windows.WindowState");
local pIcons = assert(debug.getinfo(1,"S").source:match("^@(.+[/\\])")).."../../../Images/Controls/";

--[[!
@fqxn CFS.Windows.Architect.Access.create
@desc Builds the placement editor without writing to the active game.
!]]
function Access.create(dParent, oZone, tNames, bShared)
    local tProfiles, tPickers = {}, {};
    local oPolicy = oZone.getAccess();
    local tDraft = oPolicy.draft();
    local tSpread = class.isa(oZone, CFS.Architect.Fan) and oZone.getSpread() or nil;
    local d = wx.wxDialog(dParent, wx.wxID_ANY, "Access and targeting - "..oZone.getName(),
        wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local oBook = wx.wxNotebook(d, wx.wxID_ANY);
    oBody:Add(oBook, 1, wx.wxEXPAND + wx.wxALL, 10);
    local tControls, tSeats, tRuleFields = {}, {}, {};
    local bLoading, nRule = true, 0;
    local hints = {
        Preset="Start with a group of permissions. Edit a field below to switch to Custom. Targeting rules stay unchanged.",
        Scope="One per player creates separate copies. Alliance shares a copy with a team. Game shares one copy across the game.",
        Owner="Whose object is this? Permissions set to Owner use this choice.",
        Controller="Who directs this object? Choose Owner to follow ownership, or assign control separately.",
        View="Who can see cards here when they are face up?",
        Peek="Who may look at face-down cards privately without turning them over?",
        Draw="Who may take cards from here? This does not grant permission to see the next card.",
        Place="Who may put cards here? Accept From and Card Filter still check the source and the card.",
        Select="Who may choose a card here? Selection alone does not reveal a hidden face.",
        Source="Choose whether this permission belongs to one named card, a card type or an ability.",
        Name="Enter the name of the card, card type or ability that receives this permission.",
        Action="Choose the action this source may perform on a matching target in this area.",
        Target="Limit this rule to a target type. Leave blank to allow any type.",
        Basis="Use ownership or control when checking the relationship to the target.",
        Relation="Choose whose targets qualify. Any removes the relationship restriction.",
        Choice="Let the player choose an eligible target or have the game choose at random.",
        Consent="Require permission before applying this action to the target.",
        Shape="Arrange cards in a straight line or a curve.",
        Facing="Choose which side of incoming cards faces up. Access still controls who sees the face.",
        Lifetime="Choose whether this spread stays in play or is temporary.",
        Spacing="Distance between cards as a percentage of card width. Lower values overlap more.",
        Capacity="Maximum cards in this spread. Zero means unlimited.",
        Minimum="Fewest cards a player must select in one selection.",
        Maximum="Most cards a player may select at once. Capacity controls how many cards the spread holds."
    };
    local labels = {};

    --[[!
    @fqxn CFS.Windows.Architect.Access.page
    @desc Creates a notebook page and a vertical set of fields.
    !]]
    local function page(sTitle)
        local oPanel = wx.wxPanel(oBook, wx.wxID_ANY);
        local oSizer = wx.wxBoxSizer(wx.wxVERTICAL);
        oPanel:SetSizer(oSizer);
        oBook:AddPage(oPanel, sTitle);
        return oPanel, oSizer;
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.row
    @desc Aligns the caption with all other fields in the page.
    !]]
    local function row(oPanel, oSizer, sLabel)
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        oSizer:Add(oRow, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxTOP, 8);
        labels[oRow] = wx.wxStaticText(oPanel, wx.wxID_ANY, sLabel, wx.wxDefaultPosition, wx.wxSize(152,-1));
        oRow:Add(labels[oRow], 0, wx.wxALIGN_CENTER_VERTICAL);
        return oRow;
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.choice
    @desc Creates a named single-choice field.
    !]]
    local function choice(oPanel, oRow, sKey, tValues)
        local o = wx.wxChoice(oPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tValues);
        o:SetName(sKey);
        o:SetToolTip(hints[sKey]);
        labels[oRow]:SetToolTip(hints[sKey]);
        oRow:Add(o, 1, wx.wxALIGN_CENTER_VERTICAL);
        tControls[sKey] = o;
        return o;
    end

    local dAccess, oAccess = page("Access");
    local oPreset = choice(dAccess, row(dAccess,oAccess,"Preset"), "Preset",
        {"Custom","Private","Private draw","Shared draw","Public discard","Public fan"});
    oPreset:SetSelection(0);
    local tAudiences = {"Nobody","Owner","Controller","Allies","Opponents","Everyone","Seats"};
    if (tNames) then tAudiences[#tAudiences+1] = "Profiles"; end
    local tPermissions = {"View","Peek","Draw","Place","Select"};
    local tScopes = {"Player","Alliance","Game"};
    choice(dAccess,row(dAccess,oAccess,"One per"),"Scope",tScopes);
    choice(dAccess,row(dAccess,oAccess,"Owned by"),"Owner",tScopes);
    choice(dAccess,row(dAccess,oAccess,"Controlled by"),"Controller",{"Owner","Player","Alliance","Game"});
    if (bShared) then
        for _, sKey in ipairs({"Scope","Owner","Controller"}) do tControls[sKey]:Enable(false); end
    end
    for i, sKey in ipairs(tPermissions) do
        local oRow = row(dAccess,oAccess,({"See face-up cards","Peek face-down","Draw from","Place into","Select in"})[i]);
        choice(dAccess,oRow,sKey,tAudiences);
        local oSeats = wx.wxTextCtrl(dAccess, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(112,-1));
        oSeats:SetToolTip("Seats 1 through 99. Separate numbers or inclusive ranges with commas.");
        oRow:Add(oSeats, 0, wx.wxLEFT, 6);
        tSeats[sKey] = oSeats;
        local oPick = wx.wxBitmapButton(dAccess, wx.wxID_ANY,
            wx.wxBitmap(pIcons.."Architect/Profile.png", wx.wxBITMAP_TYPE_PNG), wx.wxDefaultPosition, wx.wxSize(30,30));
        oPick:SetName("Choose profiles for "..sKey);
        oPick:SetToolTip("Choose the profiles that have this permission");
        oRow:Add(oPick, 0, wx.wxLEFT, 6);
        tPickers[sKey], tProfiles[sKey] = oPick, {};
    end
    local oPreview = wx.wxTextCtrl(dAccess, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(450,125),
        wx.wxTE_MULTILINE + wx.wxTE_READONLY);
    oAccess:Add(oPreview, 1, wx.wxEXPAND + wx.wxALL, 8);

    --[[!
    @fqxn CFS.Windows.Architect.Access.refresh
    @desc Summarizes independent audiences without exposing any card contents.
    !]]
    local function refresh()
        if (bLoading) then return; end
        for _, s in ipairs({"Scope","Owner","Controller"}) do tDraft[s] = tControls[s]:GetStringSelection(); end
        local tLines = {"One per "..tDraft.Scope:lower()..". Owner: "..tDraft.Owner..". Controller: "..tDraft.Controller.."."};
        for i, s in ipairs(tPermissions) do
            local sValue = tControls[s]:GetStringSelection();
            local bSeats = sValue == "Seats";
            tSeats[s]:Enable(bSeats);
            tPickers[s]:Enable(sValue == "Profiles");
            tDraft[s] = bSeats and tSeats[s]:GetValue() or sValue;
            local sWho = bSeats and "Seats "..tDraft[s] or sValue;
            if (sValue == "Profiles") then
                local tLabels = {};
                for j, tEntry in ipairs(tProfiles[s]) do tLabels[j] = tEntry.Profile; end
                tDraft[s] = tProfiles[s];
                sWho = #tLabels > 0 and table.concat(tLabels, ", ") or "(Choose profiles)";
            end
            tLines[i+1] = sWho.." can "..({"see face-up cards.","peek privately at face-down cards.","draw cards.","place cards.","select cards."})[i];
        end
        oPreview:ChangeValue(table.concat(tLines,"\n"));
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.populate
    @desc Loads policy fields without altering the targeting list.
    !]]
    local function populate(t)
        bLoading = true;
        if (bShared) then t.Scope, t.Owner, t.Controller = "Game", "Game", "Game"; end
        for _, s in ipairs({"Scope","Owner","Controller","View","Peek","Draw","Place","Select"}) do
            if (type(t[s]) == "table") then
                tControls[s]:SetStringSelection("Profiles");
                tProfiles[s] = t[s];
            elseif (not tControls[s]:SetStringSelection(t[s]) and tSeats[s]) then
                tControls[s]:SetStringSelection("Seats");
                tSeats[s]:ChangeValue(t[s]);
            end
        end
        bLoading = false;
        refresh();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.custom
    @desc Marks the preset as customized after any field change.
    !]]
    local function custom()
        if (bLoading) then return; end
        oPreset:SetSelection(0);
        refresh();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.preset
    @desc Applies placement permissions only. Facing and deck role remain independent.
    !]]
    local function preset()
        if (oPreset:GetSelection() > 0) then populate(oPolicy.preset(oPreset:GetStringSelection())); end
    end
    --[[!
    @fqxn CFS.Windows.Architect.Access.pickProfiles
    @desc Changes one permission in the draft. Cancel retains the previous selection.
    !]]
    local function fPickProfiles(oEvent)
        local sKey;
        for s, o in pairs(tPickers) do
            if (o:GetId() == oEvent:GetId()) then sKey = s; break; end
        end
        local dPick = wx.wxDialog(d, wx.wxID_ANY, "Profiles - "..sKey, wx.wxDefaultPosition,
            wx.wxSize(360,360), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
        local oSizer = wx.wxBoxSizer(wx.wxVERTICAL);
        local oChecks = wx.wxCheckListBox(dPick, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tNames);
        local tSelected = {};
        for _, tEntry in ipairs(tProfiles[sKey]) do tSelected[tEntry.Profile] = true; end
        for i, sName in ipairs(tNames) do oChecks:Check(i-1, tSelected[sName] == true); end
        oSizer:Add(oChecks, 1, wx.wxALL + wx.wxEXPAND, 10);
        local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
        oButtons:Add(wx.wxButton(dPick, wx.wxID_OK, "OK"), 0, wx.wxRIGHT, 6);
        oButtons:Add(wx.wxButton(dPick, wx.wxID_CANCEL, "Cancel"), 0);
        oSizer:Add(oButtons, 0, wx.wxALIGN_RIGHT + wx.wxALL, 10);
        dPick:SetSizer(oSizer);
        dPick:CentreOnParent();
        if (WindowState.showModal(dPick) == wx.wxID_OK) then
            local tEntries = {};
            for i, sName in ipairs(tNames) do
                if (oChecks:IsChecked(i-1)) then tEntries[#tEntries+1] = {Profile=sName}; end
            end
            tProfiles[sKey] = tEntries;
            custom();
        end
        dPick:Destroy();
    end
    for _, o in pairs(tPickers) do o:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, fPickProfiles); end
    populate(tDraft);
    for s, o in pairs(tControls) do
        o:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, s == "Preset" and preset or custom);
    end
    for _, o in pairs(tSeats) do o:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, custom); end

    if (tSpread) then
        local dFan, oFan = page("Spread");
        choice(dFan,row(dFan,oFan,"Arrangement"),"Shape",{"Straight","Curved"});
        choice(dFan,row(dFan,oFan,"Face"),"Facing",{"Up","Down"});
        choice(dFan,row(dFan,oFan,"Lifetime"),"Lifetime",{"Temporary","Permanent"});
        for _, s in ipairs({"Shape","Facing","Lifetime"}) do tControls[s]:SetStringSelection(tSpread[s]); end
        for i, s in ipairs({"Spacing","Capacity","Minimum","Maximum"}) do
            local oRow = row(dFan,oFan,({"Spacing (%)","Capacity (0 unlimited)","Minimum selected","Maximum selected"})[i]);
            local o = wx.wxSpinCtrl(dFan,wx.wxID_ANY,tostring(tSpread[s]),wx.wxDefaultPosition,wx.wxDefaultSize,
                wx.wxSP_ARROW_KEYS,i == 1 and 1 or 0,i == 1 and 150 or 999,tSpread[s]);
            o:SetToolTip(hints[s]);
            labels[oRow]:SetToolTip(hints[s]);
            oRow:Add(o,1);
            tControls[s] = o;
        end
    end

    local dRules, oRules = page("Targeting");
    local oBar = row(dRules,oRules,"Scoped grant");
    local oList = wx.wxChoice(dRules,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(160,-1),{});
    local grant = "A special permission for a named card, card type or ability. Leave empty for ordinary player actions.";
    oList:SetToolTip(grant);
    labels[oBar]:SetToolTip(grant);
    oBar:Add(oList,1,wx.wxALIGN_CENTER_VERTICAL);

    --[[!
    @fqxn CFS.Windows.Architect.Access.action
    @desc Provides a labeled bitmap control for adding or removing a grant.
    !]]
    local function action(sIcon,sHint)
        local o = wx.wxBitmapButton(dRules,wx.wxID_ANY,wx.wxBitmap(pIcons..sIcon..".png",wx.wxBITMAP_TYPE_PNG),
            wx.wxDefaultPosition,wx.wxSize(30,30));
        o:SetName(sHint);
        o:SetToolTip(sHint);
        oBar:Add(o,0,wx.wxLEFT,4);
        return o;
    end
    local oAdd, oRemove = action("New","Add targeting rule"), action("Delete","Remove targeting rule");
    local oSummary = wx.wxTextCtrl(dRules,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(450,78),wx.wxTE_MULTILINE+wx.wxTE_READONLY);

    --[[!
    @fqxn CFS.Windows.Architect.Access.describe
    @desc Copies the visible rule into the working draft and previews its scope.
    !]]
    local function describe()
        local r = tDraft.Rules[nRule];
        if (bLoading or not r) then return; end
        for s, o in pairs(tRuleFields) do
            if (s == "Name" or s == "Target") then r[s] = o:GetValue();
            elseif (s == "Consent") then r[s] = o:GetValue() and 1 or 0;
            else r[s] = o:GetStringSelection(); end
        end
        oList:SetString(nRule-1,nRule..". "..(r.Name == "" and "New rule" or r.Name));
        oSummary:ChangeValue(r.Source.." "..(r.Name == "" and "(unnamed)" or r.Name).." may "..r.Action:lower()..
            " in this zone. "..(r.Choice == "Random" and "Random target" or "Chosen target")..": "..
            (r.Target == "" and "any type" or r.Target)..". "..r.Basis..": "..r.Relation.."."..
            (r.Consent == 1 and " Consent required." or ""));
    end

    for _, t in ipairs({
        {"Source","Source",{"Card type","Card","Ability"}}, {"Name","Source name"},
        {"Action","Allowed action",{"Select","Attach","Inspect","Move","Draw","Place"}},
        {"Target","Target type (optional)"}, {"Basis","Relative to",{"Controller","Owner"}},
        {"Relation","Relationship",{"Self","Ally","Opponent","Any"}},
        {"Choice","Selection",{"Choose","Random"}}, {"Consent","Consent"},
    }) do
        local s, oRow, o = t[1], row(dRules,oRules,t[2]), nil;
        if (t[3]) then
            o = choice(dRules,oRow,s,t[3]);
            o:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,describe);
        elseif (s == "Consent") then
            o = wx.wxCheckBox(dRules,wx.wxID_ANY,"Require consent");
            oRow:Add(o,1);
            o:Connect(wx.wxEVT_COMMAND_CHECKBOX_CLICKED,describe);
        else
            o = wx.wxTextCtrl(dRules,wx.wxID_ANY,"");
            oRow:Add(o,1);
            o:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED,describe);
        end
        if (not t[3]) then
            o:SetToolTip(hints[s]);
            labels[oRow]:SetToolTip(hints[s]);
        end
        tRuleFields[s] = o;
    end
    oRules:Add(oSummary,1,wx.wxALL+wx.wxEXPAND,8);

    --[[!
    @fqxn CFS.Windows.Architect.Access.selectRule
    @desc Restores a rule or disables editing when no exceptions exist.
    !]]
    local function selectRule()
        bLoading = true;
        nRule = oList:GetSelection()+1;
        local r = tDraft.Rules[nRule];
        oRemove:Enable(r ~= nil);
        oList:Enable(r ~= nil);
        for s, o in pairs(tRuleFields) do
            o:Enable(r ~= nil);
            if (s == "Name" or s == "Target") then o:ChangeValue(r and r[s] or "");
            elseif (s == "Consent") then o:SetValue(r ~= nil and r[s] == 1);
            elseif (r) then o:SetStringSelection(r[s]);
            else o:SetSelection(-1); end
        end
        bLoading = false;
        if (r) then describe(); else oSummary:ChangeValue("No targeting exceptions. Use the plus icon to add a rule."); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.changeRules
    @desc Adds or removes a draft grant without committing the dialog.
    !]]
    local function changeRules(oEvent)
        if (oEvent:GetId() == oAdd:GetId()) then
            table.insert(tDraft.Rules,{Source="Card type",Name="",Action="Select",Target="",Basis="Controller",
                Relation="Self",Choice="Choose",Consent=0});
            nRule = #tDraft.Rules;
        elseif (nRule > 0) then
            table.remove(tDraft.Rules,nRule);
        end
        oList:Clear();
        for i, r in ipairs(tDraft.Rules) do oList:Append(i..". "..r.Name); end
        if (#tDraft.Rules > 0) then oList:SetSelection(math.min(nRule,#tDraft.Rules)-1); end
        selectRule();
    end
    for i, r in ipairs(tDraft.Rules) do oList:Append(i..". "..r.Name); end
    if (#tDraft.Rules > 0) then oList:SetSelection(0); end
    selectRule();
    oList:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,selectRule);
    oAdd:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,changeRules);
    oRemove:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,changeRules);

    --[[!
    @fqxn CFS.Windows.Architect.Access.commit
    @desc Checks the entire permission draft before committing either group of fields.
    !]]
    local function commit()
        refresh();
        describe();
        local oChecked = CFS.Architect.Access();
        oChecked.apply(tDraft);
        if (tSpread) then
            for _, s in ipairs({"Shape","Facing","Lifetime"}) do tSpread[s] = tControls[s]:GetStringSelection(); end
            for _, s in ipairs({"Spacing","Capacity","Minimum","Maximum"}) do tSpread[s] = tControls[s]:GetValue(); end
            oZone.setSpread(tSpread);
        end
        oPolicy.apply(tDraft);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Access.apply
    @desc Keeps the draft open on validation failure.
    !]]
    local function apply()
        local bOK, sReason = pcall(commit);
        if (not bOK) then wx.wxMessageBox(tostring(sReason),"Cannot apply settings",wx.wxOK+wx.wxICON_WARNING,d);
        elseif (d:IsModal()) then d:EndModal(wx.wxID_OK); end
    end
    local oFoot = wx.wxBoxSizer(wx.wxHORIZONTAL);
    oFoot:AddStretchSpacer();
    local oApply = wx.wxButton(d,wx.wxID_ANY,"Apply");
    oApply:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,apply);
    oFoot:Add(oApply,0,wx.wxRIGHT,6);
    oFoot:Add(wx.wxButton(d,wx.wxID_CANCEL,"Cancel"));
    oBody:Add(oFoot,0,wx.wxEXPAND+wx.wxLEFT+wx.wxRIGHT+wx.wxBOTTOM,10);
    d:SetSizerAndFit(oBody);
    d:SetMinSize(d:GetSize());
    return {dialog=d,controls=tControls,pickers=tPickers,seats=tSeats,rules=tRuleFields,add=oAdd,remove=oRemove,
        list=oList,commit=commit,preview=oPreview,summary=oSummary};
end

--[[!
@fqxn CFS.Windows.Architect.Access.show
@desc Opens the selected placement's settings and reports whether they were applied.
!]]
function Access.show(dParent,oZone,tNames,bShared)
    local t = Access.create(dParent,oZone,tNames,bShared);
    t.dialog:CentreOnParent();
    local bApplied = WindowState.showModal(t.dialog) == wx.wxID_OK;
    t.dialog:Destroy();
    return bApplied;
end

return Access;
