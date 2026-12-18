--[[!
@fqxn CFS.Windows.Architect.Clock
@desc Game-wide clock pages for the shared event editor.
!]]
local wx = require("wx");
local Clock = {};

--[[!
@fqxn CFS.Windows.Architect.Clock.build
@desc Keep pending settings and preview time separate from the game's clock.
@param any d Host dialog.
@param any oBody Main dialog sizer.
@param Clock oClock Game clock.
@ret table tView Event page, draft operations and timer cleanup.
!]]
function Clock.build(d, oBody, oClock)
    local t, tOriginal = oClock.draft(), oClock.draft();
    local tView, tFields, tPages = {}, {}, {};
    local oBook = wx.wxNotebook(d, wx.wxID_ANY);
    local oSample = wx.wxStaticText(d, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(500,62),
        wx.wxALIGN_CENTER_HORIZONTAL + wx.wxST_NO_AUTORESIZE);
    oBody:Add(oSample, 0, wx.wxEXPAND + wx.wxTOP, 10);
    oBody:Add(oBook, 1, wx.wxEXPAND + wx.wxALL, 8);
    local dPage, oBodyPage, oRow;
    local nTicks = 0;
    local tUnits = oClock.units();

    --[[!
    @fqxn CFS.Windows.Architect.Clock.build.preview
    @desc Display a running sample even while the game clock is disabled.
    !]]
    local function preview()
        local bOK, sText = pcall(oClock.preview, t, nTicks);
        if (not bOK) then
            sText = tostring(sText):match("([^\n]+)") or "Invalid settings";
            sText = sText:gsub("^.-:%d+: ", "");
        end
        if (nTicks == 0 or not bOK) then
            local oFont = wx.wxFont(d:GetFont());
            oFont:SetPointSize(bOK and t.Size or 11);
            if (bOK and t.Font ~= "") then oFont:SetFaceName((t.Font:gsub("%.[^.]+$", ""))); end
            oSample:SetFont(oFont);
            oSample:SetForegroundColour(wx.wxColour(t.Color:match("^#%x%x%x%x%x%x$") and t.Color or "#243447"));
        end
        oSample:SetLabel((sText:gsub("&","&&")));
        oSample:SetToolTip(sText);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Clock.build.changed
    @desc Refresh dependent controls and restart the preview after editing.
    !]]
    local function changed()
        nTicks = 0;
        for _, o in ipairs(tPages.Calendar) do o:Enable(t.Calendar == "Custom"); end
        tFields.ShowPeriod:Enable(t.Twelve == 1);
        for _, sKey in ipairs({"AM","PM"}) do tFields[sKey]:Enable(t.Twelve == 1 and t.ShowPeriod == 1); end
        for _, sKey in ipairs({"BC","AD"}) do tFields[sKey]:Enable(t.ShowEra == 1); end
        preview();
        if (tView.onChange) then tView.onChange(); end
    end

    local fPage = function(sName)
        dPage = wx.wxScrolledWindow(oBook, wx.wxID_ANY);
        oBodyPage = wx.wxBoxSizer(wx.wxVERTICAL);
        dPage:SetSizer(oBodyPage);
        dPage:SetScrollRate(0, 10);
        oBook:AddPage(dPage, sName);
        tPages[#tPages+1] = dPage;
    end;
    local fRow = function(sTitle)
        oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        oBodyPage:Add(oRow, 0, wx.wxEXPAND + wx.wxALL, 6);
        oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, sTitle, wx.wxDefaultPosition, wx.wxSize(166,-1)),
            0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 10);
    end;
    local fField = function(sKey, sLabel, vOptions, nMax, nWidth)
        local o, nEvent, fRead;
        if (vOptions == "check") then
            o = wx.wxCheckBox(dPage, wx.wxID_ANY, sLabel);
            if (dPage == tPages[1]) then o:SetMinSize(wx.wxSize(140,-1)); end
            o:SetValue(t[sKey] == 1);
            nEvent = wx.wxEVT_COMMAND_CHECKBOX_CLICKED;
            fRead = function() return o:GetValue() and 1 or 0; end;
        else
            if (sLabel ~= "") then
                local oLabel = wx.wxStaticText(dPage, wx.wxID_ANY, sLabel);
                if (dPage == tPages[1]) then oLabel:SetMinSize(wx.wxSize(62,-1)); end
                oRow:Add(oLabel, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 5);
            end
            local oSize = wx.wxSize(nWidth or 105,-1);
            if (type(vOptions) == "table") then
                o = wx.wxChoice(dPage, wx.wxID_ANY, wx.wxDefaultPosition, oSize, vOptions);
                local bIndex = type(t[sKey]) == "number";
                if (bIndex) then o:SetSelection(t[sKey]);
                else o:SetStringSelection(t[sKey] == "" and "Default" or t[sKey]); end
                nEvent = wx.wxEVT_COMMAND_CHOICE_SELECTED;
                fRead = function()
                    if (bIndex) then return o:GetSelection(); end
                    local s = o:GetStringSelection();
                    return s == "Default" and "" or s;
                end;
            elseif (nMax) then
                o = wx.wxSpinCtrl(dPage, wx.wxID_ANY, "", wx.wxDefaultPosition, oSize,
                    wx.wxSP_ARROW_KEYS, vOptions, nMax, t[sKey]);
                nEvent = wx.wxEVT_COMMAND_SPINCTRL_UPDATED;
                fRead = function() return o:GetValue(); end;
            else
                o = wx.wxTextCtrl(dPage, wx.wxID_ANY, t[sKey], wx.wxDefaultPosition, oSize);
                o:SetMaxLength(nWidth == 500 and 900 or 32);
                nEvent = wx.wxEVT_COMMAND_TEXT_UPDATED;
                fRead = function() return o:GetValue(); end;
            end
        end
        tFields[sKey] = o;
        if (tPages.Calendar and sKey ~= "Calendar" and dPage == tPages[2]) then
            table.insert(tPages.Calendar, o);
        end
        oRow:Add(o, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 14);
        local fEdit = function()
            local v = fRead();
            if (t[sKey] == v) then return; end
            if (sKey:match("^Position") and v > 0) then
                for _, sUnit in ipairs(tUnits) do
                    local sOther = "Position"..sUnit;
                    if (t[sOther] == v) then
                        t[sOther] = t[sKey];
                        tFields[sOther]:SetSelection(t[sOther]);
                        break;
                    end
                end
            end
            t[sKey] = v;
            changed();
        end;
        o:Connect(nEvent, fEdit);
        if (nMax) then o:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, fEdit); end
    end;
    fPage("Clock");
    oBodyPage:AddSpacer(10);
    fRow("Game clock");
    fField("Enabled","Enable clock","check");
    fField("Visible","Show during play","check");
    fRow("Start mode");
    fField("Mode","",{"Automatic","Manual","Turn-based"},nil,140);
    fRow("Per real second");
    fField("Rate","",1,100000,140);
    fField("Unit","Game unit",tUnits,nil,140);
    oBodyPage:AddSpacer(14);
    fRow("Starting date");
    fField("Year","Year",1,1000000);
    fField("Month","Month",1,900);
    fField("Day","Day",1,1000000);
    fField("Before","",{"AD","BC"},nil,64);
    fRow("Start time (numeric)");
    fField("Hour","Hour",0,99999);
    fField("Minute","Minute",0,99999);
    fField("Second","Second",0,99999);
    oBodyPage:AddSpacer(14);
    fRow("Pause during");
    fField("Menu","Menus","check");
    fField("Suspend","Suspension","check");
    fField("Animation","Animations","check");
    fField("Decision","Player decisions","check");
    fRow("Time jumps");
    fField("Jump","",{"Every event","Combine repeats","Skip events"},nil,140);
    oBodyPage:AddSpacer(14);
    fRow("Preview");
    oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, "The sample runs independently of gameplay and never fires events."));

    fPage("Calendar");
    tPages.Calendar = {};
    fRow("Calendar rules");
    fField("Calendar","",{"Gregorian","Custom"},nil,150);
    fRow("Time units");
    fField("Seconds","Seconds / min",1,100000);
    fField("Minutes","Min / hour",1,100000);
    fField("Hours","Hours / day",1,100000);
    fRow("Week");
    fField("Days","Days per week",1,10000);
    fRow("Weekday names");
    fField("Weekdays","",nil,nil,500);
    fRow("Month names");
    fField("Months","",nil,nil,500);
    fRow("Fixed weeks / month");
    fField("Weeks","",0,10000);
    oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, "Zero uses the day counts below. Fixed months follow the list of names."));
    fRow("Days per month");
    fField("Lengths","",nil,nil,500);
    fRow("Extra leap day");
    fField("Leap","Every N years (0 disables)",0,100000);
    fField("LeapMonth","In month",1,900);
    fRow("Long intervals");
    fField("Years","Years per century",1,1000);
    fField("Centuries","Centuries per millennium",1,1000);

    fPage("Display");
    fRow("Hour format");
    fField("Twelve","",{"Numerical (17:00)","Split day (5:00 PM)"},nil,180);
    fField("ShowPeriod","Show AM / PM","check");
    fField("AM","AM",nil,nil,80);
    fField("PM","PM",nil,nil,80);
    fRow("Year format");
    fField("ShowEra","Show era with year","check");
    fField("BC","BC",nil,nil,80);
    fField("AD","AD",nil,nil,80);
    fRow("Formatting");
    fField("Pad","Leading zeros","check");
    fField("HideZero","Hide zero values","check");
    fField("Names","Use day and month names","check");
    fRow("Separator");
    fField("Separator","",nil,nil,80);
    oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, "Clear for compact time, e.g. 1700 with hour and minute visible."));
    local tFonts = {"Default"};
    local pFonts = FS.Game.Fonts;
    if (wx.wxDirExists(pFonts)) then
        local oDir = wx.wxDir(pFonts);
        if (oDir:IsOpened()) then
            local bMore, sName = oDir:GetFirst("", wx.wxDIR_FILES);
            while (bMore) do
                if (sName:lower():match("%.[ot]tf$")) then tFonts[#tFonts+1] = sName; end
                bMore, sName = oDir:GetNext();
            end
        end
        oDir:delete();
    end
    if (t.Font ~= "" and not wx.wxFileExists(pFonts.."/"..t.Font)) then
        tFonts[#tFonts+1] = t.Font;
    end
    fRow("Game font");
    fField("Font","",tFonts,nil,250);
    fField("Size","Size",6,36,75);
    fField("Color","Color (#RRGGBB)");
    for _, sUnit in ipairs(tUnits) do
        fRow(sUnit);
        fField("Position"..sUnit,"Position",{"Hidden","1","2","3","4","5","6","7","8","9"});
        tFields["Position"..sUnit]:SetToolTip("Choosing an occupied position swaps the two units.");
        fField("Label"..sUnit,"Suffix",nil,nil,180);
    end

    fPage("Event Order");
    fRow("Simultaneous events");
    local oList = wx.wxListBox(dPage, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(200,220));
    for sName in t.Order:gmatch("[^,]+") do oList:Append(sName); end
    oList:SetSelection(0);
    oRow:Add(oList, 0, wx.wxRIGHT, 12);
    local oButtons = wx.wxBoxSizer(wx.wxVERTICAL);
    oRow:Add(oButtons);
    for i, sName in ipairs({"Move up","Move down","Reset to Default"}) do
        local oButton = wx.wxButton(dPage, wx.wxID_ANY, sName);
        oButtons:Add(oButton, 0, wx.wxEXPAND + wx.wxBOTTOM, 6);
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            local n = oList:GetSelection();
            local nNext = n + (i == 1 and -1 or 1);
            if (i == 3) then
                for j, sUnit in ipairs(tUnits) do oList:SetString(j-1,sUnit); end
                nNext = 0;
            elseif (n >= 0 and nNext >= 0 and nNext < #tUnits) then
                local s = oList:GetString(n);
                oList:SetString(n,oList:GetString(nNext));
                oList:SetString(nNext,s);
            else return; end
            oList:SetSelection(nNext);
            local tOrder = {};
            for j = 1,#tUnits do tOrder[j] = oList:GetString(j-1); end
            t.Order = table.concat(tOrder,",");
            changed();
        end);
    end
    for _, dTab in ipairs(tPages) do dTab:FitInside(); end
    tView.panel = wx.wxPanel(oBook, wx.wxID_ANY);
    tView.body = wx.wxBoxSizer(wx.wxVERTICAL);
    tView.panel:SetSizer(tView.body);
    oBook:AddPage(tView.panel,"Events");
    tView.showEvents = function() oBook:SetSelection(oBook:GetPageCount()-1); end;
    tView.dirty = function()
        for sKey, v in pairs(t) do if (v ~= tOriginal[sKey]) then return true; end end
        return false;
    end;
    tView.snapshot = function() tOriginal = oClock.draft(); end;
    tView.apply = function(bRestore)
        if (not bRestore and t.Font ~= "") then
            assert(wx.wxFileExists(pFonts.."/"..t.Font), "Choose an available game font.");
        end
        oClock.apply(bRestore and tOriginal or t);
    end;
    changed();
    local oTimer = wx.wxTimer(d,wx.wxNewId());
    d:Connect(oTimer:GetId(),wx.wxEVT_TIMER,function()
        nTicks = nTicks+1;
        preview();
    end);
    oTimer:Start(1000);
    tView.stop = function() oTimer:Stop(); oTimer:delete(); end;
    return tView;
end

return Clock;
