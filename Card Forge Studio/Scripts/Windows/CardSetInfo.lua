--[[!
@fqxn CFS.Windows.CardSetInfo
@desc Groups all cards in the current data window by one column. The saved column belongs to the card set and never changes grid filters or row order.
!]]
local wx          = require("wx");
local Base64      = require("Plugins.LuaEx.lib.base64");
local CardSetInfo = {};
local _tPalette   = {"#2164B5", "#D46516", "#00816B", "#A14691", "#B63F45", "#59912D", "#7252BC", "#BB8706"};
local _nPageSize  = #_tPalette;

--[[!
@fqxn CFS.Windows.CardSetInfo.Functions.count
@desc Counts exact displayed values across the entire source. Keep empty values distinct from literal labels.
@param table tRows Full base or final rows.
@param string sColumn Selected header.
@param table|nil tSchemas Per-row game headers for distinguishing missing columns.
@return table tGroups Values sorted by frequency and then by value.
!]]
function CardSetInfo.count(tRows, sColumn, tSchemas)
    local tCounts, tGroups = {}, {};
    local nAbsent = 0;
    for nRow, tRow in ipairs(tRows) do
        if (tSchemas and not tSchemas[nRow][sColumn]) then
            nAbsent = nAbsent + 1;
        else
            local sValue = tRow[sColumn] or "";
            tCounts[sValue] = (tCounts[sValue] or 0) + 1;
        end
    end
    for sValue, nCount in pairs(tCounts) do
        tGroups[#tGroups + 1] = {value = sValue, count = nCount};
    end
    table.sort(tGroups, function(tLeft, tRight)
        if (tLeft.count ~= tRight.count) then return tLeft.count > tRight.count; end
        return tLeft.value < tRight.value;
    end);
    if (nAbsent > 0) then tGroups[#tGroups + 1] = {value = "(no column)", absent = true, count = nAbsent}; end
    return tGroups;
end

--[[!
@fqxn CFS.Windows.CardSetInfo.Private.settings
@desc Retains the opening metadata snapshot for conflict detection. Store only the selected header, encoded like Sort Order.
@vis private
!]]
local function settings(pInfo, pActive)
    if (not pInfo or pInfo == "") then return; end
    local tModel = require("Windows.Editors.Common").model({{name = "Card Set Info", path = pInfo, kind = "ini"}});
    local tFile  = tModel.files[1];
    local sText  = tFile.original;
    local sBreak = sText:find("\r\n", 1, true) and "\r\n" or "\n";
    local bActive, nStart, nEnd, sSaved;
    for nFirst, sLine in (sText.."\n"):gmatch("()([^\n]*)\n") do
        sLine = sLine:gsub("\r$", "");
        if (nFirst == 1) then sLine = sLine:gsub("^\239\187\191", "   "); end
        local sSection = sLine:match("^%s*%[([^%]]+)%]%s*$");
        if (sSection) then
            bActive = sSection == "Data.Info";
            if (bActive) then
                assert(not nStart, "Duplicate Data.Info section in Info.ini.");
                nStart, nEnd = nFirst + #sLine, nFirst + #sLine;
            end
        elseif (bActive and sLine:match("^%s*Column%s*=")) then
            assert(not sSaved, "Duplicate column preference in Data.Info.");
            nStart, nEnd = nFirst, nFirst + #sLine;
            sSaved = sLine:match("=%s*(.-)%s*$");
        end
    end
    local function fSave(sHeader)
        assert((pActive or pInfo) == FS.CardSet.Info, "Card set changed. Reopen Card Set Info.");
        local sValue = Base64.enc(sHeader);
        if (sSaved == sValue) then return; end
        local sLine = "Column="..sValue;
        if (nStart) then
            tFile.text = sText:sub(1, nStart - 1)..(sSaved and "" or sBreak)..sLine..sText:sub(nEnd);
        else
            tFile.text = sText..sBreak.."[Data.Info]"..sBreak..sLine..sBreak;
        end
        tModel.save();
    end
    return sSaved, fSave;
end

--[[!
@fqxn CFS.Windows.CardSetInfo.Private.chart
@desc Draws the pie and its matching bar legend together. Off-page values retain their share of the full pie.
@vis private
!]]
local function chart(tGroups, nTotal, nPage, oFont)
    local oBitmap = wx.wxBitmap(760, 380, 24);
    local oDC     = wx.wxMemoryDC();
    oDC:SelectObject(oBitmap);
    oDC:SetBackground(wx.wxWHITE_BRUSH);
    oDC:Clear();
    local oGC = assert(wx.wxGraphicsContext.Create(oDC));
    oGC:SetPen(wx.wxTRANSPARENT_PEN);
    local oHeading = wx.wxFont(oFont);
    oHeading:SetWeight(wx.wxFONTWEIGHT_BOLD);
    local function fText(sText, nX, nY, bRight, bHeading)
        oGC:SetFont(bHeading and oHeading or oFont, wx.wxColour(bHeading and "#20354B" or "#34465A"));
        local nWidth, nHeight = oGC:GetTextExtent(sText);
        oGC:DrawText(sText, bRight and nX - nWidth or nX, nY - nHeight / 2);
    end
    local function fFill(sColor)
        oGC:SetBrush(wx.wxBrush(wx.wxColour(sColor)));
    end
    local nFirst = (nPage - 1) * _nPageSize + 1;
    local nLast  = math.min(nFirst + _nPageSize - 1, #tGroups);
    local nShown = 0;
    local nVisible = nLast - nFirst + 1;
    if (#tGroups > nVisible) then nVisible = nVisible + 1; end
    local nTop = 65 + (9 - nVisible) * 18;
    local tLabels = {};
    fText("Share of all cards", 24, 24, false, true);
    fText("Value", 312, 24, false, true);
    fText("Cards", 654, 24, true, true);
    fText("Share", 740, 24, true, true);
    fFill("#E5EAF0");
    oGC:DrawRectangle(20, 44, 720, 1);
    oGC:DrawEllipse(22, 89, 244, 244);
    if (#tGroups == 0) then
        fText("No cards.", 312, 78);
    end
    for nIndex = nFirst, nLast + 1 do
        local bOther = nIndex > nLast;
        if (bOther and nShown == nTotal) then break; end
        local nSlot  = nIndex - nFirst + 1;
        local nY     = nTop + (nSlot - 1) * 36;
        local nCount = bOther and nTotal - nShown or tGroups[nIndex].count;
        local sColor = bOther and "#8793A3" or _tPalette[nSlot];
        local sValue = bOther and "All other values" or tGroups[nIndex].value;
        local sLabel = sValue == "" and "(blank)" or sValue:gsub("[%c]", " ");
        if (not bOther and (sValue == "(blank)" or sValue == "All other values" or (sValue == "(no column)" and not tGroups[nIndex].absent))) then
            sLabel = '"'..sLabel..'"';
        end
        tLabels[nSlot] = sLabel;
        oGC:SetFont(oFont, wx.wxColour("#34465A"));
        if (#sLabel > 200 or oGC:GetTextExtent(sLabel) > 155) then
            local nLimit = math.min(50, utf8.len(sLabel) or 0);
            repeat
                nLimit = nLimit - 1;
                sLabel = sValue:sub(1, (utf8.offset(sValue, nLimit + 1) or 1) - 1):gsub("[%c]", " ").."…";
            until nLimit <= 0 or oGC:GetTextExtent(sLabel) <= 155
        end
        fFill(sColor);
        if (nCount == nTotal and nTotal > 0) then
            oGC:DrawEllipse(22, 89, 244, 244);
        elseif (nCount > 0) then
            local nStart = 2 * math.pi * (nShown / nTotal - 0.25);
            local nEnd   = 2 * math.pi * ((nShown + nCount) / nTotal - 0.25);
            local oPath  = oGC:CreatePath();
            oPath:MoveToPoint(144, 211);
            oPath:AddArc(144, 211, 122, nStart, nEnd, true);
            oPath:CloseSubpath();
            oGC:FillPath(oPath, wx.wxODDEVEN_RULE);
            oPath:delete();
        end
        nShown = nShown + nCount;
        oGC:DrawRoundedRectangle(290, nY - 6, 12, 12, 2);
        fText(sLabel, 312, nY);
        fFill("#EDF1F5");
        oGC:DrawRoundedRectangle(478, nY - 6, 118, 12, 3);
        fFill(sColor);
        oGC:DrawRectangle(478, nY - 6, nCount == 0 and 0 or math.max(1, 118 * nCount / nTotal), 12);
        fText(tostring(nCount), 654, nY, true, true);
        local nShare = nTotal == 0 and 0 or 100 * nCount / nTotal;
        local sShare = nCount == 0 and "0%" or nShare < 0.05 and "<0.1%" or nShare >= 99.95 and nCount < nTotal and ">99.9%" or string.format("%.1f%%", nShare);
        fText(sShare, 740, nY, true);
    end
    oGC:delete();
    oDC:SelectObject(wx.wxNullBitmap);
    oDC:delete();
    return oBitmap, tLabels, nTop;
end

--[[!
@fqxn CFS.Windows.CardSetInfo.Private.readSet
@desc Read saved rows without activating the card set, executing its scripts or attempting recovery.
@vis private
!]]
local function readSet(tSet)
    if (tSet.rows) then return; end
    local pRoot = assert(FS.CardSet.GetRoot(tSet.game, tSet.id), "Missing card set folder.");
    local pColumns = pRoot.."/"..FILESPEC_CARDSET_COLUMNS.Full;
    local Save = require("ProcSys.Save");
    Save.checkPending(pColumns);
    local tRows, tHeaders = ProcSys.ReadBaseData(pRoot.."/"..FILESPEC_CARDSET_DATA.Full);
    Save.checkPending(pColumns);
    require("ProcSys.CSV").syncColumns(tHeaders);
    assert(#tHeaders > 0, "No columns in "..tSet.name);
    tSet.rows, tSet.headers = tRows, tHeaders;
end

--[[!
@fqxn CFS.Windows.CardSetInfo.Private.gameData
@desc Combine Base Data across different schemas. Keep the source set for each row separately from user columns.
@vis private
!]]
local function gameData(tSets)
    local tRows, tSources, tHeaders = {}, {}, {"Card set"};
    local tUses, tSchemas = {}, {};
    for _, tSet in ipairs(tSets) do
        readSet(tSet);
        local tColumns = {};
        for _, sHeader in ipairs(tSet.headers) do
            tColumns[sHeader] = true;
            if (not tUses[sHeader]) then tHeaders[#tHeaders + 1] = sHeader; end
            tUses[sHeader] = true;
        end
        for _, tRow in ipairs(tSet.base or tSet.rows) do
            tRows[#tRows + 1] = tRow;
            tSources[#tSources + 1] = tSet.name;
            tSchemas[#tRows] = tColumns;
        end
    end
    return {rows = tRows, schemas = tSchemas, sources = tSources, headers = tHeaders, column = 1};
end

--[[!
@fqxn CFS.Windows.CardSetInfo.Private.details
@desc List the cards in one group. The hand estimate assumes one copy per row and sampling without replacement.
@vis private
!]]
local function details(dParent, tData, tGroup)
    local dView = wx.wxDialog(dParent, wx.wxID_ANY, "Matching cards");
    local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    local oList = wx.wxListBox(dView, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(500, 290), {}, wx.wxLB_HSCROLL);
    local nTotal = #tData.rows;
    local sColumn = tData.headers[tData.column];
    for nRow, tRow in ipairs(tData.rows) do
        local sSource = tData.sources and tData.sources[nRow];
        local sValue = sSource and tData.column == 1 and sSource or tRow[sColumn] or "";
        local bAbsent = tData.schemas and tData.column > 1 and not tData.schemas[nRow][sColumn];
        if ((bAbsent and tGroup.absent) or (not bAbsent and not tGroup.absent and sValue == tGroup.value)) then
            local sName = tRow.Name or tRow.name or tRow.NAME or "";
            oList:Append((sSource and sSource.."   /   " or "#"..nRow.."   ")..sName:gsub("[%c]", " "));
        end
    end
    oLayout:Add(oList, 1, wx.wxALL + wx.wxEXPAND, 12);
    if (not tData.sources) then
        local oHand = wx.wxSpinCtrl(dView, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(86, -1), wx.wxSP_ARROW_KEYS, 1, nTotal, math.min(5, nTotal));
        local oOdds = wx.wxStaticText(dView, wx.wxID_ANY, "");
        local function fOdds()
            local nMiss = 1;
            for nDraw = 0, oHand:GetValue() - 1 do
                nMiss = nMiss * (nTotal - tGroup.count - nDraw) / (nTotal - nDraw);
                if (nMiss <= 0) then break; end
            end
            oOdds:SetLabel(string.format("Chance of at least one match in this hand   %.2f%%", 100 * (1 - nMiss)));
        end
        oHand:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, fOdds);
        oHand:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, fOdds);
        fOdds();
        local oLine = wx.wxBoxSizer(wx.wxHORIZONTAL);
        oLine:Add(wx.wxStaticText(dView, wx.wxID_ANY, "Hand size"), 0, wx.wxALIGN_CENTER_VERTICAL);
        oLine:Add(oHand, 0, wx.wxLEFT + wx.wxRIGHT, 10);
        oLine:Add(oOdds, 0, wx.wxALIGN_CENTER_VERTICAL);
        oLayout:Add(oLine, 0, wx.wxLEFT + wx.wxRIGHT, 12);
        oLayout:Add(wx.wxStaticText(dView, wx.wxID_ANY, "Assumes one copy of each card in the set, drawn without replacement."), 0, wx.wxLEFT + wx.wxTOP, 12);
    end
    oLayout:Add(wx.wxButton(dView, wx.wxID_CANCEL, "Close"), 0, wx.wxALIGN_RIGHT + wx.wxALL, 12);
    dView:SetSizerAndFit(oLayout);
    dView:CentreOnParent();
    dView:ShowModal();
    dView:Destroy();
end

--[[!
@fqxn CFS.Windows.CardSetInfo.Functions.show
@desc Browse set and game charts using a dialog-local snapshot. The editor retains its current set and selection.
@param any dParent Invoking grid window.
@param table tSession Shared card session.
@param boolean bFinal Use Final Data for the active card set only.
!]]
function CardSetInfo.show(dParent, tSession, bFinal)
    if (#tSession.headers == 0) then return; end
    local oGame, oActive = ProcSys.GetActiveGame(), ProcSys.GetActiveCardSet();
    local tSets, tNames, nActive = {}, {}, nil;
    for nIndex, oSet in ipairs(oGame.GetAllCardSets()) do
        local sName = oSet.GetName();
        tNames[sName] = (tNames[sName] or 0) + 1;
        local tSet = {name = sName, id = oSet.GetUUID(), game = oGame.GetUUID()};
        if (tSet.id == oActive.GetUUID()) then
            nActive = nIndex;
            tSet.headers, tSet.base = tSession.headers, tSession.base;
            tSet.rows = bFinal and tSession.final or tSession.base;
        end
        tSets[nIndex] = tSet;
    end
    assert(nActive, "The active card set is missing from the game.");
    local dDialog = wx.wxDialog(dParent, wx.wxID_ANY, "Info - "..oGame.GetName());
    local oBook = wx.wxNotebook(dDialog, wx.wxID_ANY);
    local dSet, dGame = wx.wxPanel(oBook, wx.wxID_ANY), wx.wxPanel(oBook, wx.wxID_ANY);
    local oSet = wx.wxChoice(dSet, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(205, -1), {});
    for nIndex, tSet in ipairs(tSets) do
        if (tNames[tSet.name] > 1) then tSet.name = tSet.name.." ["..nIndex.."]"; end
        oSet:Append(tSet.name..(nIndex == nActive and " (active)" or ""));
    end
    oSet:SetSelection(nActive - 1);
    local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    oLayout:Add(oBook, 1, wx.wxEXPAND + wx.wxALL, 8);
    oLayout:Add(wx.wxButton(dDialog, wx.wxID_CANCEL, "Close"), 0, wx.wxALIGN_RIGHT + wx.wxBOTTOM + wx.wxRIGHT, 10);
    dDialog:SetSizer(oLayout);

    -- Both pages use the same chart, navigation and hit testing.
    local function page(dPanel, bGame)
        local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
        local oTop = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oBottom = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oColumn = wx.wxChoice(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(170, -1), {});
        local oTotal = wx.wxStaticText(dPanel, wx.wxID_ANY, "");
        local oChart = wx.wxStaticBitmap(dPanel, wx.wxID_ANY, wx.wxBitmap(760, 380, 24));
        local oPrev = wx.wxButton(dPanel, wx.wxID_ANY, "Previous");
        local oNext = wx.wxButton(dPanel, wx.wxID_ANY, "Next");
        local oRange = wx.wxStaticText(dPanel, wx.wxID_ANY, "");
        local oFont = wx.wxFont(dDialog:GetFont());
        oFont:SetPixelSize(wx.wxSize(0, 15));
        if (not bGame) then oTop:Add(oSet, 0, wx.wxRIGHT, 12); end
        oTop:Add(wx.wxStaticText(dPanel, wx.wxID_ANY, "Group by"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 8);
        oTop:Add(oColumn, 0);
        oTop:AddStretchSpacer();
        oTop:Add(oTotal, 0, wx.wxALIGN_CENTER_VERTICAL);
        oBody:Add(oTop, 0, wx.wxEXPAND + wx.wxALL, 12);
        oBody:Add(oChart, 0, wx.wxLEFT + wx.wxRIGHT, 12);
        oBottom:Add(oPrev, 0);
        oBottom:Add(oRange, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT + wx.wxRIGHT, 10);
        oBottom:Add(oNext, 0);
        oBottom:AddStretchSpacer();
        local sTip = bGame and "Base Data includes current edits. Click a group for its cards." or "Click a group for matching cards and draw odds.";
        oBottom:Add(wx.wxStaticText(dPanel, wx.wxID_ANY, sTip), 0, wx.wxALIGN_CENTER_VERTICAL);
        oBody:Add(oBottom, 0, wx.wxEXPAND + wx.wxALL, 12);
        dPanel:SetSizer(oBody);
        local tData, tGroups, tLabels, nTop, nPage, sLast;
        local function refresh(nStep)
            if (nStep == 0) then
                nPage = 1;
                if (bGame and tData.column == 1) then
                    tGroups = {};
                    for _, tSet in ipairs(tSets) do
                        tGroups[#tGroups + 1] = {value = tSet.name, count = #(tSet.base or tSet.rows)};
                    end
                else
                    tGroups = CardSetInfo.count(tData.rows, tData.headers[tData.column], tData.schemas);
                end
            end
            local nPages = math.max(1, math.ceil(#tGroups / _nPageSize));
            nPage = math.max(1, math.min(nPages, nPage + nStep));
            local oBitmap;
            oBitmap, tLabels, nTop = chart(tGroups, #tData.rows, nPage, oFont);
            oChart:SetBitmap(oBitmap);
            oBitmap:delete();
            sLast = ""; oChart:SetToolTip("");
            local sSource = bGame and (#tSets.." sets") or tData.base and (bFinal and "Final Data" or "Base Data") or "Saved Base Data";
            oTotal:SetLabel(string.format("%s   |   %d cards   |   %d groups", sSource, #tData.rows, #tGroups));
            oPrev:Enable(nPage > 1);
            oNext:Enable(nPage < nPages);
            oRange:SetLabel(string.format("Page %d of %d", nPage, nPages));
            dPanel:Layout();
        end
        local function selectData(tNew)
            tData = tNew;
            oColumn:Clear();
            for nIndex, sHeader in ipairs(tData.headers) do
                oColumn:Append(bGame and nIndex > 1 and "Column - "..sHeader or sHeader);
            end
            oColumn:SetSelection(tData.column - 1);
            refresh(0);
        end
        local function navigate(nStep)
            if (not tData) then return; end
            tData.column = oColumn:GetSelection() + 1;
            local bOK, sError = pcall(refresh, nStep);
            if (not bOK) then require("Errors").report(sError); end
        end
        oColumn:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function() navigate(0); end);
        oPrev:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() navigate(-1); end);
        oNext:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() navigate(1); end);
        local function hit(oEvent)
            if (not tGroups) then return; end
            local nX, nY = oEvent:GetX(), oEvent:GetY();
            if (nX >= 285) then return math.floor((nY - nTop + 18) / 36) + 1; end
            local nDX, nDY = nX - 144, nY - 211;
            if (nDX * nDX + nDY * nDY > 122 * 122 or #tData.rows == 0) then return; end
            local nTarget = math.atan(nDX, -nDY) % (2 * math.pi) / (2 * math.pi) * #tData.rows;
            for nSlot = 1, #tLabels do
                local tGroup = tGroups[(nPage - 1) * _nPageSize + nSlot];
                if (nSlot > _nPageSize or not tGroup or nTarget < tGroup.count) then return nSlot; end
                nTarget = nTarget - tGroup.count;
            end
        end

        oChart:Connect(wx.wxEVT_MOTION, function(oEvent)
            local nSlot = hit(oEvent);
            local sText = nSlot and tLabels[nSlot] or "";
            if (sText ~= sLast) then oChart:SetToolTip(sText); sLast = sText; end
            oEvent:Skip();
        end);
        oChart:Connect(wx.wxEVT_LEFT_UP, function(oEvent)
            local nSlot = hit(oEvent);
            if (not nSlot or nSlot < 1 or nSlot > _nPageSize) then return; end
            local tGroup = tGroups[(nPage - 1) * _nPageSize + nSlot];
            if (tGroup and tGroup.count > 0) then
                local bOK, sError = pcall(details, dDialog, tData, tGroup);
                if (not bOK) then require("Errors").report(sError); end
            end
        end);
        return selectData;
    end

    local fSet = page(dSet, false);
    local fGame = page(dGame, true);
    oBook:AddPage(dSet, "Card Set", true);
    oBook:AddPage(dGame, "Game", false);
    local nCurrent = nActive;
    local function selectSet(nIndex)
        local tSet = tSets[nIndex];
        readSet(tSet);
        if (not tSet.column) then
            local pInfo = FS.CardSet.GetInfoINIPath(tSet.game, tSet.id);
            local sSaved, fSave = settings(pInfo, FS.CardSet.Info);
            tSet.save, tSet.column = fSave, 1;
            for nHeader, sHeader in ipairs(tSet.headers) do
                if (Base64.enc(sHeader) == sSaved) then tSet.column = nHeader; break; end
                if (sHeader:lower() == "type") then tSet.column = nHeader; end
            end
            tSet.original = (sSaved or nIndex ~= nActive) and tSet.column or nil;
        end
        fSet(tSet);
        nCurrent = nIndex;
    end
    oSet:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function()
        local bOK, sError = pcall(selectSet, oSet:GetSelection() + 1);
        if (not bOK) then
            oSet:SetSelection(nCurrent - 1);
            require("Errors").report(sError);
        end
    end);
    local bLoaded, bClosed = false, false;
    oBook:Connect(wx.wxEVT_NOTEBOOK_PAGE_CHANGED, function(oEvent)
        if (not bClosed and not bLoaded and oEvent:GetSelection() == 1) then
            local bOK, sError = pcall(function() fGame(gameData(tSets)); end);
            bLoaded = bOK;
            if (not bOK) then
                oBook:ChangeSelection(0);
                require("Errors").report(sError);
            end
        end
        oEvent:Skip();
    end);
    local bOK, sError = pcall(function()
        selectSet(nActive);
        dDialog:Fit();
        dDialog:CentreOnParent();
        dDialog:ShowModal();
        for _, tSet in ipairs(tSets) do
            if (tSet.save and tSet.original ~= tSet.column) then tSet.save(tSet.headers[tSet.column]); end
        end
    end);
    bClosed = true;
    dDialog:Destroy();
    if (not bOK) then error(sError, 0); end
end

return CardSetInfo;

