--[[!
@fqxn CFS.Windows.Architect.Play
@desc Local seat previews reuse the game profiles, card renderer and dice without editing the design.
!]]
local wx = require("wx");
local Layout = require("Architect.Layout");
local Canvas = require("Windows.Architect.Canvas");
local Preview = require("Windows.Architect.DeckPreview");
local WindowState = require("Windows.WindowState");
local TableLayout = require("Architect.TableLayout");
local TableView = require("Windows.Architect.TableView");
local Play = {};

--[[!
@fqxn CFS.Windows.Architect.Play.configure
@desc Share player counts between the table map and preview setup.
@param any dParent Architect frame.
@param table tLayout Active layout.
@param boolean bGlobal Allow all seats in a global preview.
@param boolean bMap Show the standalone map instead of starting a preview.
@ret table tSeats Selected layouts when starting a preview.
@ret table tNames Seat labels.
@ret number nViewer Selected player or zero for all seats.
!]]
local function configure(dParent, tLayout, bGlobal, bMap)
    local sTitle = bMap and "Table View" or bGlobal and "Global preview" or "Player preview";
    local d = wx.wxDialog(dParent, wx.wxID_ANY, sTitle, wx.wxDefaultPosition,
        bMap and wx.wxSize(1120, 720) or wx.wxSize(480, 420), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    d:SetMinSize(bMap and wx.wxSize(940, 500) or wx.wxSize(400, 330));
    local oMain = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oRight = bMap and wx.wxBoxSizer(wx.wxVERTICAL);
    local tMap = bMap and TableView.create(d, oRight);
    local tShared = bMap and tLayout.selectProfile(0);
    local tLimits = {};
    local nLow,nHigh = tLayout.limits();
    local bAdjust = false;
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    oBody:Add(wx.wxStaticText(d, wx.wxID_ANY, "Players per profile"), 0, wx.wxALL, 12);
    local dList = wx.wxScrolledWindow(d, wx.wxID_ANY);
    dList:SetScrollRate(0, 16);
    local oRows = wx.wxBoxSizer(wx.wxVERTICAL);
    local tCounts, tSeats, tNames = {}, {}, {};
    local nFree = 99;
    for i in ipairs(tLayout.profileNames()) do
        local nMin,nMax = tLayout.selectProfile(i).profile.limits();
        tLimits[i] = {nMin,nMax};
        nFree = nFree-nMin;
    end
    for i, sName in ipairs(tLayout.profileNames()) do
        local nMin, nMax = tLayout.selectProfile(i).profile.limits();
        local nValue = nMin;
        if (nMin == 0 and nMax > 0 and nFree > 0) then nValue, nFree = 1, nFree-1; end
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oLabel = wx.wxStaticText(dList, wx.wxID_ANY, sName.." ("..nMin.." - "..nMax..")");
        oLabel:SetMinSize(wx.wxSize(1,-1));
        oLabel:SetToolTip(sName);
        oRow:Add(oLabel, 1, wx.wxALIGN_CENTER_VERTICAL);
        local oCount = wx.wxSpinCtrl(dList, wx.wxID_ANY, "", wx.wxDefaultPosition,
            wx.wxSize(80, -1), wx.wxSP_ARROW_KEYS, nMin, nMax, nValue);
        oCount:SetName(sName);
        oCount:Enable(nMin ~= nMax);
        tCounts[i] = oCount;
        oRow:Add(oCount, 0, wx.wxRIGHT, 8);
        oRows:Add(oRow, 0, wx.wxEXPAND + wx.wxBOTTOM, 6);
    end
    dList:SetSizer(oRows);
    oBody:Add(dList, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    local oSlider = wx.wxSlider(d, wx.wxID_ANY, nLow, nLow, math.max(nLow+1,nHigh));
    oSlider:SetToolTip("Change the total player count. Adjust individual profiles above to choose the mix.");
    oSlider:Enable(nLow ~= nHigh);
    oBody:Add(oSlider,0,wx.wxEXPAND + wx.wxALL,12);
    local oTotal = wx.wxStaticText(d, wx.wxID_ANY, "");
    oBody:Add(oTotal, 0, wx.wxALL, 12);
    local oSeat = wx.wxChoice(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {});
    if (bMap) then oBody:Add(wx.wxStaticText(d, wx.wxID_ANY, "Home seat"), 0, wx.wxLEFT + wx.wxBOTTOM, 12); end
    oSeat:SetName(bMap and "Home seat" or "Play as");
    oSeat:Show(not bGlobal);
    oBody:Add(oSeat, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oOK;
    if (not bMap) then
        oOK = wx.wxButton(d, wx.wxID_OK, "Start preview");
        oButtons:Add(oOK, 0, wx.wxRIGHT, 8);
    end
    oButtons:Add(wx.wxButton(d, wx.wxID_CANCEL, bMap and "Close" or "Cancel"), 0);
    oBody:Add(oButtons, 0, wx.wxALL + wx.wxALIGN_RIGHT, 12);
    dList:SetMinSize(wx.wxSize(265,120));
    oMain:Add(oBody,bMap and 0 or 1,wx.wxEXPAND);
    if (bMap) then oMain:Add(oRight,1,wx.wxEXPAND + wx.wxALL,12); end
    d:SetSizer(oMain);

    --[[!
    @fqxn CFS.Windows.Architect.Play.update
    @desc Rebuilds the seat list in profile order and enforces the overall player limit.
    !]]
    local function update()
        if (bAdjust) then return; end
        local nSelected = math.max(0, oSeat:GetSelection());
        oSeat:Clear();
        tSeats, tNames = {}, {};
        local nTotal = 0;
        for i, oCount in ipairs(tCounts) do
            local tSource = tLayout.selectProfile(i);
            nTotal = nTotal + oCount:GetValue();
            for j = 1, math.min(oCount:GetValue(), 99-#tSeats) do
                tSeats[#tSeats+1] = tSource;
                tNames[#tSeats] = "Seat "..#tSeats.." - "..tSource.profile.getName();
                oSeat:Append(tNames[#tSeats]);
            end
        end
        if (#tSeats > 0) then oSeat:SetSelection(math.min(nSelected, #tSeats-1)); end
        local bValid = nTotal >= 1 and nTotal <= 99;
        if (oOK) then oOK:Enable(bValid); end
        oSlider:SetValue(math.max(nLow,math.min(nHigh,nTotal)));
        oTotal:SetLabel(bValid and ("Players: "..nTotal.."   (allowed: "..nLow.." - "..nHigh..")")
            or "Choose 1 to 99 players.");
        if (tMap) then tMap.update(bValid and tSeats or {}, tShared, oSeat:GetSelection()+1); end
    end
    oSlider:Connect(wx.wxEVT_COMMAND_SLIDER_UPDATED,function()
        local tValues = {};
        for i,o in ipairs(tCounts) do tValues[i] = o:GetValue(); end
        local tNew = TableLayout.distribute(tValues,tLimits,oSlider:GetValue());
        bAdjust = true;
        for i,n in ipairs(tNew) do tCounts[i]:SetValue(n); end
        bAdjust = false;
        update();
    end);
    oSeat:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,function()
        if (tMap and oSeat:GetSelection() >= 0) then tMap.update(tSeats,tShared,oSeat:GetSelection()+1); end
    end);
    for _, oCount in ipairs(tCounts) do
        oCount:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, update);
        oCount:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, update);
    end
    update();
    d:CentreOnParent();
    local nResult = WindowState.showModal(d);
    if (bMap) then d:Destroy(); return; end
    update();
    local nViewer = bGlobal and 0 or oSeat:GetSelection()+1;
    local bStart = nResult == wx.wxID_OK and oOK:IsEnabled() and (bGlobal or nViewer > 0);
    d:Destroy();
    if (bStart) then return tSeats, tNames, nViewer; end
end

--[[!
@fqxn CFS.Windows.Architect.Play.tableView
@desc Inspect the seating plan without starting a preview or loading card art.
@param any dParent Architect frame.
@param table tLayout Current layout.
@ret void none No return value.
!]]
function Play.tableView(dParent, tLayout)
    configure(dParent, tLayout, false, true);
end

--[[!
@fqxn CFS.Windows.Architect.Play.visible
@desc Evaluates automatic face visibility. Seats are independent players until alliances are defined.
!]]
local function visible(tPolicy, nViewer, nSeat, tSources)
    if (nViewer == 0 or tPolicy.View == "Everyone") then return true; end
    if (type(tPolicy.View) == "table") then
        local sName = tSources[nViewer].profile.getName();
        for _, tEntry in ipairs(tPolicy.View) do
            if (tEntry.Profile == sName) then return true; end
        end
        return false;
    end
    local bOwner = tPolicy.Owner == "Player" and nViewer == nSeat;
    if (tPolicy.View == "Owner") then return bOwner; end
    if (tPolicy.View == "Controller") then
        return (tPolicy.Controller == "Owner" and bOwner) or (tPolicy.Controller == "Player" and nViewer == nSeat);
    end
    if (tPolicy.View == "Opponents") then return tPolicy.Owner == "Player" and nViewer ~= nSeat; end
    for sPart in tPolicy.View:gmatch("[^,]+") do
        local a, b = sPart:match("(%d+)%s*%-%s*(%d+)");
        a = tonumber(a or sPart);
        if (a and nViewer >= a and nViewer <= (tonumber(b) or a)) then return true; end
    end
    return false;
end

--[[!
@fqxn CFS.Windows.Architect.Play.show
@desc Opens the current design in a scrollable seat grid. Only the global preview has a perspective selector.
!]]
function Play.show(dParent, tLayout, bGlobal)
    local tSources, tNames, nViewer = configure(dParent, tLayout, bGlobal);
    if (not tSources) then return; end
    local d = wx.wxDialog(dParent, wx.wxID_ANY, bGlobal and "Global preview" or "Player preview",
        wx.wxDefaultPosition, wx.wxSize(1120, 760), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    d:SetMinSize(wx.wxSize(620, 450));
    local oBody, oHeader = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oSwitch;
    if (bGlobal) then
        oHeader:Add(wx.wxStaticText(d, wx.wxID_ANY, "View as"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 8);
        oSwitch = wx.wxChoice(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(260,-1), {"All seats"});
        for _, sName in ipairs(tNames) do oSwitch:Append(sName); end
        oSwitch:SetSelection(0);
        oHeader:Add(oSwitch, 0, wx.wxALIGN_CENTER_VERTICAL);
    else
        oHeader:Add(wx.wxStaticText(d, wx.wxID_ANY, tNames[nViewer]), 0, wx.wxALIGN_CENTER_VERTICAL);
    end
    oHeader:AddStretchSpacer();
    oHeader:Add(wx.wxButton(d, wx.wxID_CANCEL, "Close"), 0);
    oBody:Add(oHeader, 0, wx.wxALL + wx.wxEXPAND, 10);
    local dTable = wx.wxScrolledWindow(d, wx.wxID_ANY);
    dTable:SetScrollRate(12, 12);
    -- Zero is the shared surface. It never enters the player selector or the seat count.
    local tShared = tLayout.selectProfile(0);
    local nStart = #tShared.root.getChildZones() > 0 and 0 or 1;
    tSources[0], tNames[0] = tShared, tShared.profile.getName();
    local oGrid = wx.wxGridSizer(0, math.min(3, math.ceil(math.sqrt(#tSources + 1 - nStart))), 8, 8);
    local oStatus = wx.wxStaticText(d, wx.wxID_ANY, "Layout preview  |  Ctrl-wheel to zoom  |  Drag a die to roll");
    local tSeats, tFirst, tSourceFacing = {}, {}, {};
    local tCards = {links = {}, display = {}, decks = tLayout.decks, session = tLayout.session};

    --[[!
    @fqxn CFS.Windows.Architect.Play.refresh
    @desc Redraws the seats when a shared card bitmap becomes available.
    !]]
    local function refresh()
        for _, t in pairs(tSeats) do t.canvas.panel:Refresh(false); end
    end
    local tPreview = Preview.create(tCards, refresh);
    for i = nStart, #tSources do
        local tSource = tSources[i];
        local t = Layout.previewSeat(tSource);
        tSeats[i] = t;
        t.viewer, t.hidden, t.preview = {}, {}, tPreview;
        tFirst[tSource] = tFirst[tSource] or i;
        local oSeat = wx.wxBoxSizer(wx.wxVERTICAL);
        t.label = wx.wxStaticText(dTable, wx.wxID_ANY, tNames[i]);
        oSeat:Add(t.label, 0, wx.wxBOTTOM, 4);
        for oZone, sKind in pairs(t.kinds) do
            if (sKind == "Fan" or sKind == "Hand") then tSourceFacing[oZone] = oZone.getSpread().Facing; end
            if (oZone.getAccess().draft().Scope == "Game" and tFirst[tSource] ~= i) then t.hidden[oZone] = true; end
        end
        for oZone, nRecipe in pairs(t.links) do
            tCards.links[oZone], tCards.display[oZone] = nRecipe, t.display[oZone];
        end

        --[[!
        @fqxn CFS.Windows.Architect.Play.status
        @desc Identifies the seat reporting a die result.
        !]]
        local function status(sText)
            oStatus:SetLabel(tNames[i].."  |  "..(sText or ""));
        end
        t.canvas = Canvas.create(dTable, t.root, nil, nil, t.kinds, t.grid, t.dice, status, t);
        t.canvas.panel:SetMinSize(wx.wxSize(365, 265));
        t.canvas.rollMode(true);
        t.canvas.refresh(nil, false, false, t.grid.spacing);
        oSeat:Add(t.canvas.panel, 1, wx.wxEXPAND);
        oGrid:Add(oSeat, 1, wx.wxEXPAND);
    end
    dTable:SetSizer(oGrid);
    oBody:Add(dTable, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 10);
    oBody:Add(oStatus, 0, wx.wxALL, 10);
    d:SetSizer(oBody);

    --[[!
    @fqxn CFS.Windows.Architect.Play.perspective
    @desc Recomputes visible faces from the unmodified placement settings on every seat switch.
    !]]
    local function perspective()
        if (oSwitch) then nViewer = oSwitch:GetSelection(); end
        for i, t in pairs(tSeats) do
            t.viewer.active = t.shared or nViewer == 0 or nViewer == i;
            t.label:SetLabel(tNames[i]..(not t.shared and i == nViewer and "  (You)" or ""));
            for oZone, sKind in pairs(t.kinds) do
                local bVisible = visible(oZone.getAccess().draft(), nViewer, i, tSources);
                if (t.display[oZone]) then
                    t.display[oZone].up = bVisible and oZone.getDisplay().up;
                elseif (sKind == "Fan" or sKind == "Hand") then
                    local tSpread = oZone.getSpread();
                    tSpread.Facing = bVisible and tSourceFacing[oZone] or "Down";
                    oZone.setSpread(tSpread);
                end
            end
        end
        dTable:Layout();
        refresh();
    end
    if (oSwitch) then oSwitch:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, perspective); end
    perspective();
    tPreview.sync();
    d:CentreOnParent();
    WindowState.showModal(d);
    tPreview.close();
    for _, t in pairs(tSeats) do t.canvas.rollMode(false); end
    d:Destroy();
end

return Play;
