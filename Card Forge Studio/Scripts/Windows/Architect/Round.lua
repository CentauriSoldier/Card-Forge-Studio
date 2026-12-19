--[[!
@fqxn CFS.Windows.Architect.Round
@desc Edit one game-wide sequence beside Phases. Layout save owns persistence.
!]]
local wx = require("wx");
local Round = {};

--[[!
@fqxn CFS.Windows.Architect.Round.create
@desc Add the Rounds tab. An empty sequence uses the table's seat order.
@param any oTabs Architect's side notebook.
@param table tLayout Layout sharing the round settings and profile names.
@param function fChanged Refresh pending layout changes.
@ret table tView Controls and profile refresh action.
!]]
function Round.create(oTabs, tLayout, fChanged)
    local tRound = tLayout.round;
    local tSlots = tRound.slots;
    local d = wx.wxScrolledWindow(oTabs, wx.wxID_ANY);
    d:SetScrollRate(8, 8);
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local nSides = wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT;
    local function label(sText)
        local oLabel = wx.wxStaticText(d, wx.wxID_ANY, sText);
        oBody:Add(oLabel, 0, nSides + wx.wxTOP, 8);
        return oLabel;
    end
    local function choice(tValues)
        local oChoice = wx.wxChoice(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tValues);
        oChoice:SetMinSize(wx.wxSize(100, -1));
        oChoice:SetSelection(0);
        oBody:Add(oChoice, 0, nSides + wx.wxTOP, 8);
        return oChoice;
    end
    label("Seat direction");
    local oDirection = choice({"Clockwise", "Counterclockwise"});
    oDirection:SetStringSelection(tRound.direction);
    oDirection:SetToolTip("Start at seat 1. Direction decides which matching seat goes next within each profile.");
    local oHeading = label("Turn order");
    local oList = wx.wxListBox(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(150, 108), {}, wx.wxLB_HSCROLL);
    oList:SetToolTip("Read from top to bottom. A repeated profile continues with its next player and wraps around. Empty profiles are skipped.");
    oBody:Add(oList, 1, nSides + wx.wxTOP, 8);
    local oBar = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local function button(sName, sTip)
        local oButton = wx.wxButton(d, wx.wxID_ANY, sName, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxBU_EXACTFIT);
        oButton:SetToolTip(sTip);
        oBar:Add(oButton, 1, wx.wxRIGHT, 3);
        return oButton;
    end
    local oAdd = button("Add", "Append a row, then choose its profile and turn count below.");
    local oRemove = button("Remove", "Remove the selected row. Removing the last row restores automatic seat order.");
    local oUp = button("Up", "Move this row earlier in the round.");
    local oDown = button("Down", "Move this row later in the round.");
    oBody:Add(oBar, 0, nSides + wx.wxTOP, 8);
    label("Profile");
    local oProfile = choice(tLayout.profileNames());
    oProfile:SetToolTip("Select who takes these turns. You can use a profile more than once.");
    label("Turns in this row");
    local oMode = choice({"Fixed number", "Variable"});
    local oFixed = wx.wxSpinCtrl(d, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxSP_ARROW_KEYS, 1, 99, 1);
    oBody:Add(oFixed, 0, nSides + wx.wxTOP, 8);
    oFixed:SetToolTip("A fixed number of turns. If necessary, start again with the first player in this profile.");
    local oVariable = choice({"Count"});
    oVariable:SetToolTip("Count gives one turn to each player in this profile at the start of the round.");
    local oHelp = label("");
    oBody:AddSpacer(8);
    d:SetSizer(oBody);
    local bLoading = false;
    local function describe(i)
        local tSlot = tSlots[i];
        return i..".  "..tSlot.Profile.."  ("..(tSlot.Variable or tSlot.Fixed)..")";
    end
    local function mode(bSelected)
        local bFixed = oMode:GetSelection() == 0;
        oFixed:Enable(bSelected and bFixed);
        oVariable:Enable(bSelected and not bFixed);
        oHelp:SetLabel(not bSelected and "One turn per seat. Add a row\nto choose the order by profile."
            or bFixed and "Players take turns in seat order,\nrepeating if needed."
            or "Count gives each player in this\nprofile one turn.");
        d:Layout();
    end
    local function selectRow(i)
        bLoading = true;
        local tSlot = tSlots[i];
        if (tSlot) then
            oList:SetSelection(i-1);
            oProfile:SetStringSelection(tSlot.Profile);
            oMode:SetSelection(tSlot.Fixed and 0 or 1);
            oFixed:SetValue(tSlot.Fixed or 1);
        else
            oMode:SetSelection(1);
        end
        oRemove:Enable(tSlot ~= nil);
        oUp:Enable(i > 1);
        oDown:Enable(i < #tSlots);
        oMode:Enable(tSlot ~= nil);
        oProfile:Enable(tSlot ~= nil);
        mode(tSlot ~= nil);
        bLoading = false;
    end
    local function refresh(i)
        local nRow = i or oList:GetSelection()+1;
        oHeading:SetLabel(#tSlots == 0 and "Automatic seat order" or "Turn order");
        oList:Clear();
        for j = 1, #tSlots do oList:Append(describe(j)); end
        selectRow(math.min(#tSlots, math.max(1, nRow)));
    end
    local function edit()
        if (bLoading) then return; end
        local i = oList:GetSelection()+1;
        if (not tSlots[i]) then return; end
        local tSlot = {Profile=oProfile:GetStringSelection()};
        if (oMode:GetSelection() == 0) then
            tSlot.Fixed = math.max(1, math.min(99, oFixed:GetValue()));
        else
            tSlot.Variable = oVariable:GetStringSelection();
        end
        tSlots[i] = tSlot;
        oList:SetString(i-1, describe(i));
        mode(true);
        fChanged();
    end
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function() selectRow(oList:GetSelection()+1); end);
    oDirection:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function()
        tRound.direction = oDirection:GetStringSelection();
        fChanged();
    end);
    for _, oChoice in ipairs({oMode, oVariable, oProfile}) do
        oChoice:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, edit);
    end
    oFixed:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, edit);
    oFixed:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, edit);
    oAdd:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        tSlots[#tSlots+1] = {Profile=oProfile:GetStringSelection(), Variable="Count"};
        refresh(#tSlots);
        fChanged();
    end);
    oRemove:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        local i = oList:GetSelection()+1;
        if (not tSlots[i]) then return; end
        table.remove(tSlots, i);
        refresh(i);
        fChanged();
    end);
    for nStep, oButton in pairs({[-1]=oUp, [1]=oDown}) do
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            local i = oList:GetSelection()+1;
            local j = i+nStep;
            if (not tSlots[i] or not tSlots[j]) then return; end
            tSlots[i], tSlots[j] = tSlots[j], tSlots[i];
            refresh(j);
            fChanged();
        end);
    end
    local function profiles()
        oProfile:Clear();
        for _, sName in ipairs(tLayout.profileNames()) do oProfile:Append(sName); end
        oProfile:SetSelection(0);
        refresh();
    end
    refresh();
    oTabs:AddPage(d, "Rounds", false);
    oTabs:SetPageToolTip(oTabs:GetPageCount()-1, "A round ends after the last scheduled turn. Use Count to include each player in a profile.\nCheck the resulting turns in Table View. Edit round events under Engine Scripts > Game.");
    return {profiles=profiles, list=oList, direction=oDirection, profile=oProfile, mode=oMode, fixed=oFixed,
        variable=oVariable, add=oAdd, remove=oRemove, up=oUp, down=oDown};
end

return Round;
