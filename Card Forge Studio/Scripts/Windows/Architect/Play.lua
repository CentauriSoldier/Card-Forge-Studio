--[[!
@fqxn CFS.Windows.Architect.Play
@desc Launch saved projects in the bundled Engine. Table View stays in Architect.
!]]
local wx = require("wx");
local Layout = require("Architect.Layout");
local WindowState = require("Windows.WindowState");
local TableLayout = require("Architect.TableLayout");
local TableView = require("Windows.Architect.TableView");
local Play = {};
local workers = {};
local Storage = require("Architect.Storage");

-- Keep the test setup independent of an open layout draft. The editor model
-- checks for external changes between opening the dialog and starting a test.
local function testSetup(pArchitect)
    local name = "ArchitectTest.lua";
    local path = (pArchitect:match("^(.*[/\\])") or "")..name;
    local file = {path=path,name=name,kind="lua"};
    local exists = wx.wxFileExists(path);
    local model = require("Windows.Editors.Common").model(exists and {file} or {});
    local setup = {Version=1,Players={},Seat=1};
    if (exists) then
        file = model.files[1];
        setup = Storage.decode(file.original);
        assert(type(setup.Players)=="table" and type(setup.Seat)=="number" and setup.Seat>=1 and setup.Seat<=99,
            "Invalid test setup.");
        for _,row in ipairs(setup.Players) do
            assert(type(row.Profile)=="string" and type(row.Count)=="number" and row.Count>=0 and row.Count<=99,
                "Invalid profile count.");
        end
    end
    local function save(names,counts,viewer)
        setup.Players = {};
        for i,s in ipairs(names) do setup.Players[i] = {Profile=s,Count=counts[i]}; end
        if (viewer>0) then setup.Seat=viewer; end
        file.text = Storage.encode(setup);
        assert(Storage.encode(Storage.decode(file.text))==file.text,"Invalid test setup.");
        if (exists) then model.save();
        else
            file.missing = true;
            model.files[1] = file;
            model.restore(1);
        end
    end
    return setup,save;
end

-- Prepare only Studio's runtime while choosing seats. Architect owns the
-- temporary directory and monitors the launcher even if it rejects a second test.
local function prepare(pArchitect)
    local file = wx.wxFileName(pArchitect);
    file:Normalize(wx.wxPATH_NORM_DOTS+wx.wxPATH_NORM_ABSOLUTE);
    local game = file:GetFullPath():gsub("\\","/"):match("^(.*)/[^/]+$");
    file:delete();
    local id = game and game:match("([^/]+)$");
    if (not id or not string.isuuid(id) or not APP_PATH or not _Bin) then return; end
    local lua,script = _Bin.."/lua.exe",APP_PATH.."/Scripts/Windows/Architect/PreviewWorker.lua";
    if (not wx.wxFileExists(lua) or not wx.wxFileExists(script)) then return; end
    local token = string.uuid(true);
    local path = wx.wxFileName.GetTempDir().."/cfe-setup-"..token;
    if ((path..game..lua..script):find('["%c]') or not wx.wxMkdir(path)) then return; end
    local marker = io.open(path.."/open","wb");
    if (not marker) then wx.wxRmdir(path); return; end
    marker:close();
    local cmd = string.format('"%s" "%s" "%s" WIN "%s" %s --idle "%s" %d',
        lua,script,APP_PATH,game,id,path,wx.wxGetProcessId());
    local pid = wx.wxExecute(cmd,wx.wxEXEC_ASYNC+(wx.wxEXEC_HIDE_CONSOLE or 32));
    if (pid<=0) then wx.wxRemoveFile(path.."/open"); wx.wxRmdir(path); return; end
    local events = wx.wxEvtHandler();
    local timer = wx.wxTimer(events,wx.wxNewId());
    local worker = {pid=pid,token=token,timer=timer};
    workers[events] = worker;
    -- Overlap the first shared back with Engine startup. Only use a recipe
    -- whose set is unambiguous. The Engine still requests the actual top card.
    function worker.prime()
        local data = require("Architect.Storage").open(pArchitect);
        for _,row in ipairs(data.Table) do
            local settings = row.Settings and row.Settings[1];
            if (row.Kind=="Deck" and settings and settings.Facing=="Down" and (settings.Recipe or 0)>0) then
                local rules = data.Decks[settings.Recipe].rules;
                local set = rules[1].id;
                if (not string.isuuid(set)) then return; end
                for _,rule in ipairs(rules) do if (rule.id~=set) then return; end end
                local info = game.."/CardSets/"..set.."/Info.ini";
                local options = require("Exporter").get("PNG").load(info);
                if (options.backs~="shared") then return; end
                local color = FS.CardSet.GetBackgroundColor(info,"ForgeCanvasColor");
                local file = io.open(path.."/starting","wb");
                if (not file) then return; end
                local wrote = file:write(set,"\n",color,"\n",worker.engine,"\n",math.max(1,options.backRow),"\n");
                if (file:close() and wrote) then wx.wxRenameFile(path.."/starting",path.."/bind",false); end
                return;
            end
        end
    end
    function worker.stop()
        if (wx.wxFileExists(path.."/open")) then wx.wxRemoveFile(path.."/open"); end
    end
    events:Connect(timer:GetId(),wx.wxEVT_TIMER,function()
        if (not wx.wxProcess.Exists(pid)) then
            timer:Stop();
            worker.pid = nil;
            wx.wxFileName.Rmdir(path,wx.wxRMDIR_RECURSIVE or 2);
            workers[events] = nil;
        elseif (worker.engine and not wx.wxProcess.Exists(worker.engine)) then
            worker.stop();
        end
    end);
    timer:Start(200);
    return worker;
end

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
local function configure(dParent, tLayout, bGlobal, bMap, tSetup)
    local sTitle = bMap and "Table View" or bGlobal and "Global Test" or "Single Seat Test";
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
    local tSaved,nSeat = {},1;
    if (tSetup) then
        for _,row in ipairs(tSetup.Players) do tSaved[row.Profile] = row.Count; end
        nSeat = tSetup.Seat;
    end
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
        nValue = math.min(nMax,math.max(nMin,tSaved[sName] or nValue));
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
    local oTurns, oRound;
    if (bMap) then
        oRound = wx.wxStaticText(d, wx.wxID_ANY, "Round order");
        oBody:Add(oRound, 0, wx.wxLEFT + wx.wxTOP, 12);
        oTurns = wx.wxListBox(d, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(265, 82), {}, wx.wxLB_HSCROLL);
        oTurns:SetToolTip("Each line is one turn. The last turn ends the round. Change the rules on the Rounds tab.");
        oBody:Add(oTurns, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    end
    if (not bMap) then oBody:Add(wx.wxStaticText(d,wx.wxID_ANY,"Uses saved files only. Unsaved edits stay in Architect."),0,wx.wxLEFT,12); end
    local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oOK;
    if (not bMap) then
        oOK = wx.wxButton(d, wx.wxID_OK, "Start Test");
        oButtons:Add(oOK, 0, wx.wxRIGHT, 8);
    end
    oButtons:Add(wx.wxButton(d, wx.wxID_CANCEL, bMap and "Close" or "Cancel"), 0);
    oBody:Add(oButtons, 0, wx.wxALL + wx.wxALIGN_RIGHT, 12);
    dList:SetMinSize(wx.wxSize(265, bMap and 72 or 120));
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
        if (tMap) then
            local tTurns = bValid and tLayout.round.resolve(tSeats) or {};
            oRound:SetLabel("Round order ("..#tTurns..(#tTurns == 1 and " turn)" or " turns)"));
            oTurns:Clear();
            for i, nSeat in ipairs(tTurns) do
                local a = tSeats[nSeat];
                local tNamesPhase = {};
                for j,o in ipairs(tLayout.turns.sequence(a)) do tNamesPhase[j] = o.getName(); end
                oTurns:Append(i..".  "..tNames[nSeat].." / "..(a.turn and a.turn.name or "All phases")
                    .." / "..(#tNamesPhase > 0 and table.concat(tNamesPhase," > ") or "No phases"));
            end
            if (bValid and #tTurns == 0) then oTurns:Append("No scheduled profile has players."); end
            tMap.update(bValid and tSeats or {}, tShared, oSeat:GetSelection()+1);
        end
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
    if (tSetup) then
        local values,total = {},0;
        for i,o in ipairs(tCounts) do values[i]=o:GetValue(); total=total+values[i]; end
        local mix = TableLayout.distribute(values,tLimits,math.max(1,nLow,math.min(nHigh,99,total)));
        bAdjust = true;
        for i,n in ipairs(mix) do tCounts[i]:SetValue(n); end
        bAdjust = false;
    end
    update();
    if (not bGlobal and #tSeats>0) then oSeat:SetSelection(math.max(1,math.min(#tSeats,math.floor(nSeat)))-1); end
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
@fqxn CFS.Windows.Architect.Play.show
@desc Read fresh profile limits and pass only the saved path and seat choices to the Engine.
!]]
function Play.show(dParent,pArchitect,bGlobal,sGame)
    local bOK,tLayout = pcall(Layout.open,pArchitect);
    if (not bOK) then
        wx.wxMessageBox(tostring(tLayout),"Cannot open saved layout",wx.wxOK+wx.wxICON_ERROR,dParent);
        return;
    end
    local loaded,setup,save = pcall(testSetup,pArchitect);
    if (not loaded) then
        wx.wxMessageBox("Cannot read ArchitectTest.lua. Using defaults and leaving the file unchanged.\n"..tostring(setup),
            "Test settings",wx.wxOK+wx.wxICON_WARNING,dParent);
        setup,save = nil,nil;
    end
    local worker = prepare(pArchitect);
    local tSeats,_,nViewer = configure(dParent,tLayout,bGlobal,false,setup);
    if (not tSeats) then
        if (worker) then worker.stop(); end
        return;
    end
    local tCounts = {};
    for i in ipairs(tLayout.profileNames()) do
        local tArea = tLayout.selectProfile(i);
        local n = 0;
        for _,t in ipairs(tSeats) do if (t == tArea) then n = n+1; end end
        tCounts[i] = n;
    end
    local pRoot = assert(debug.getinfo(1,"S").source:match("^@(.+[/\\])"));
    local oPath = wx.wxFileName(pRoot.."../../../Engine/Bin/Windows/Card Forge Engine.exe");
    oPath:Normalize(wx.wxPATH_NORM_DOTS+wx.wxPATH_NORM_ABSOLUTE);
    local pEngine = oPath:GetFullPath();
    oPath:delete();
    local sTitle = sGame:gsub('[%c"\\]'," ");
    local sCommand = string.format('"%s" --architect "%s" %s %d "%s"',pEngine,pArchitect,table.concat(tCounts,","),nViewer,sTitle);
    if (worker and worker.pid) then
        sCommand = sCommand..string.format(" --worker %s %d",worker.token,worker.pid);
    end
    local pid = wx.wxFileExists(pEngine) and wx.wxExecute(sCommand,wx.wxEXEC_ASYNC) or 0;
    if (worker) then
        if (pid>0) then
            worker.engine = pid;
            if (worker.pid) then pcall(worker.prime); end
        else
            worker.stop();
        end
    end
    if (pid>0 and save) then
        local saved,reason = pcall(save,tLayout.profileNames(),tCounts,nViewer);
        if (not saved) then
            wx.wxMessageBox(tostring(reason),"Cannot save ArchitectTest.lua",wx.wxOK+wx.wxICON_WARNING,dParent);
        end
    end
    if (pid<=0) then
        wx.wxMessageBox("Could not start "..pEngine,"Engine launch failed",wx.wxOK+wx.wxICON_ERROR,dParent);
    end
end

return Play;
