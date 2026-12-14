--[[!
@fqxn CFS.Windows.DataGrid
@desc
<section aria-label="Data Grid overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">Data Grid</h2><p style="font-size:1.15rem;margin:0">The common grid supplies table controls for both data windows.</p></div>
<h3>How it fits into your work</h3><p>Search, filter, sort, select cards, create rows, compare card counts by column with Info, and choose an export scope from the common interface.</p>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.DataSession">Shared Data Session</a></h3><p style="margin:0">The shared session keeps both grids looking at the same underlying cards.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.GridStyle">GridStyle</a></h3><p style="margin:0">GridStyle keeps row stripes, text, and index colors consistent between data windows.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.NewCards">NewCards</a></h3><p style="margin:0">New Cards collects the quantity for a batch of new source rows.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.Columns">Columns</a></h3><p style="margin:0">Column Management changes the source table structure with a focused interface.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.ExportOptions">ExportOptions</a></h3><p style="margin:0">Export Options saves the active set’s image, data, gallery, and package choices independently.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">Base and final windows share the controls but keep their source-versus-result roles.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual methods, inputs, and results.</p>
</section>
!]]

-- Native grid window shared by the editable and processed data views.
local wx = require("wx");
local GridStyle = require("Windows.GridStyle");
local dCodeEditor = require("Windows.CodeEditor");
local dLog = require("Windows.Log");
local Log = CFS.Log;
local DataGrid = {};
local CSV = require("ProcSys.CSV");
local tExportTypes = {"PNG", "Atlas", "CSV", "JSON", "Lua", "HTML", "Zip"};
local WindowState = require("Windows.WindowState");
local _tWindowStates = {
    BaseData = {
        savePosition = true,
        saveSize     = true,
        saveVisible  = true,
    },
    FinalData = {
        savePosition = true,
        saveSize     = true,
        saveVisible  = true,
    },
};
for sName, tOptions in pairs(_tWindowStates) do WindowState.register(sName, tOptions); end

-- Edit a detached per-set draft. Applying preferences never writes card rows.
function DataGrid.showOrder(dParent, tSession)
    local tSettings = tSession.options.onSortSettings();
    local tKeys = tSettings.keys;
    local dDialog = wx.wxDialog(dParent, wx.wxID_ANY, "Sort Order", wx.wxDefaultPosition, wx.wxSize(570, 420),
        wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    local oMode = wx.wxChoice(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize,
        {"Append new cards (keep row order)", "Sort on Save"});
    oMode:SetSelection((#tKeys > 0 or tSettings.problem) and 1 or 0);
    local oColumns = wx.wxChoice(dDialog, wx.wxID_ANY);
    local oList = wx.wxListCtrl(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(500, 150),
        wx.wxLC_REPORT + wx.wxLC_SINGLE_SEL);
    for nIndex, sTitle in ipairs({"Priority", "Base column", "Direction"}) do
        oList:InsertColumn(nIndex - 1, sTitle);
        oList:SetColumnWidth(nIndex - 1, ({75, 265, 135})[nIndex]);
    end
    local oWarning = wx.wxStaticText(dDialog, wx.wxID_ANY, "");
    oWarning:SetForegroundColour(wx.wxColour("#CC2020"));
    local oActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oFinish = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oApply = wx.wxButton(dDialog, wx.wxID_OK, "Apply");
    local oCancel = wx.wxButton(dDialog, wx.wxID_CANCEL, "Cancel");
    local tButtons = {};

    local function fSelection()
        return oList:GetNextItem(-1, wx.wxLIST_NEXT_ALL, wx.wxLIST_STATE_SELECTED) + 1;
    end

    local function fRefresh(nSelect)
        local bSort = oMode:GetSelection() == 1;
        local tErrors = require("Windows.DataSession").checkOrder(tSession.headers, tKeys);
        local tUsed = {};
        oList:DeleteAllItems();
        for nIndex, tKey in ipairs(tKeys) do
            local nRow = nIndex - 1;
            tUsed[tKey.column] = true;
            oList:InsertItem(nRow, tostring(nIndex));
            oList:SetItem(nRow, 1, tErrors[nIndex] or tKey.column);
            oList:SetItem(nRow, 2, tKey.descending and "Descending" or "Ascending");
            if (tErrors[nIndex]) then oList:SetItemTextColour(nRow, wx.wxColour("#CC2020")); end
        end
        if (#tKeys > 0) then
            local nRow = math.min(math.max(nSelect, 1), #tKeys) - 1;
            oList:SetItemState(nRow, wx.wxLIST_STATE_SELECTED, wx.wxLIST_STATE_SELECTED);
            oList:EnsureVisible(nRow);
        end
        oColumns:Clear();
        for _, sHeader in ipairs(tSession.headers) do
            if (not tUsed[sHeader]) then oColumns:Append(sHeader); end
        end
        if (oColumns:GetCount() > 0) then oColumns:SetSelection(0); end
        oColumns:Enable(bSort and oColumns:GetCount() > 0);
        oList:Enable(bSort);
        for sAction, oButton in pairs(tButtons) do
            local bAvailable = #tKeys > 0;
            if (sAction == "Add") then bAvailable = oColumns:GetCount() > 0; end
            oButton:Enable(bSort and bAvailable);
        end
        local sError = tSettings.problem or (next(tErrors) and "Remove the invalid columns marked in red.")
            or (#tKeys == 0 and "Add at least one column.");
        oWarning:SetLabel(bSort and sError or "");
        oApply:Enable(not bSort or not sError);
        dDialog:Layout();
    end

    oActions:Add(oColumns, 1, wx.wxRIGHT, 4);
    for _, sAction in ipairs({"Add", "Remove", "Up", "Down", "Reverse"}) do
        local oButton = wx.wxButton(dDialog, wx.wxID_ANY, sAction);
        tButtons[sAction] = oButton;
        oActions:Add(oButton, 0, wx.wxLEFT, 3);
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            local nIndex = fSelection();
            if (sAction == "Add" and oColumns:GetSelection() >= 0) then
                nIndex = #tKeys + 1;
                tKeys[nIndex] = {column = oColumns:GetStringSelection(), descending = false};
            elseif (tKeys[nIndex]) then
                if (sAction == "Remove") then table.remove(tKeys, nIndex);
                elseif (sAction == "Reverse") then tKeys[nIndex].descending = not tKeys[nIndex].descending;
                elseif (sAction == "Up" or sAction == "Down") then
                    local nOther = nIndex + (sAction == "Up" and -1 or 1);
                    if (tKeys[nOther]) then
                        tKeys[nOther], tKeys[nIndex] = tKeys[nIndex], tKeys[nOther];
                        nIndex = nOther;
                    end
                end
            end
            fRefresh(nIndex);
        end);
    end
    tButtons.Reverse:SetToolTip("Switch the selected column between ascending and descending.");
    oMode:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function() fRefresh(1); end);
    oFinish:Add(oApply, 0, wx.wxRIGHT, 6);
    oFinish:Add(oCancel, 0);
    oLayout:Add(oMode, 0, wx.wxALL + wx.wxEXPAND, 10);
    oLayout:Add(wx.wxStaticText(dDialog, wx.wxID_ANY, "Save writes every card in this set. Filters only change which cards you see."), 0, wx.wxLEFT, 10);
    oLayout:Add(oList, 1, wx.wxALL + wx.wxEXPAND, 10);
    oLayout:Add(oActions, 0, wx.wxLEFT + wx.wxRIGHT + wx.wxEXPAND, 10);
    oLayout:Add(oWarning, 0, wx.wxALL, 10);
    oLayout:Add(oFinish, 0, wx.wxALL + wx.wxALIGN_RIGHT, 10);
    dDialog:SetSizer(oLayout);
    fRefresh(1);
    dDialog:SetMinSize(oLayout:GetMinSize());
    dDialog:CentreOnParent();
    local bApply = dDialog:ShowModal() == wx.wxID_OK and oApply:IsEnabled();
    local bSort = oMode:GetSelection() == 1;
    dDialog:Destroy();
    if (bApply) then
        local bOK, sError = pcall(tSettings.apply, bSort and tKeys or {});
        if (not bOK) then wx.wxMessageBox(tostring(sError), "Sort Order", wx.wxOK + wx.wxICON_WARNING, dParent); end
    end
end

--[[!
@fqxn CFS.Windows.DataGrid.Functions.create
@pulsarlua function DataGrid.create
@desc Creates a base or final data grid bound to a shared session, including filtering, sorting, export, selection, and synchronized scrolling.
@param any tSession Session.
@param any bFinal Final.
!]]
function DataGrid.create(tSession, bFinal)
    local sTitle        = bFinal and "Final Data" or "Base Data";
    local dFrame        = wx.wxFrame(wx.NULL, wx.wxID_ANY, sTitle, wx.wxDefaultPosition, wx.wxSize(900, 650));
    local dPanel        = wx.wxPanel(dFrame, wx.wxID_ANY);
    local oLayout       = wx.wxBoxSizer(wx.wxVERTICAL);
    local oTools        = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oSearch       = wx.wxTextCtrl(dPanel, wx.wxID_ANY, "");
    local sSource       = bFinal and "Final" or "Base";
    local oFilterColumn = wx.wxChoice(dPanel, wx.wxID_ANY);
    local oFilterText   = wx.wxTextCtrl(dPanel, wx.wxID_ANY, "");
    local oSort         = wx.wxChoice(dPanel, wx.wxID_ANY);
    local oDescending   = wx.wxCheckBox(dPanel, wx.wxID_ANY, "Descending");
    local oGrid         = wx.wxGrid(dPanel, wx.wxID_ANY);
    local oActions      = wx.wxBoxSizer(wx.wxVERTICAL);
    local oActionLine   = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oLeftActions  = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oExportActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.readableButton
    @desc Builds a bitmap-backed button with readable native-font text.
    @param any sLabel Label.
    @vis private
    !]]
    local function readableButton(sLabel)
        local sIcon = sLabel:gsub("[^%w]", "");
        local pIcons = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."../../Images/Controls/";
        local oBitmap = wx.wxBitmap(pIcons..sIcon..".png", wx.wxBITMAP_TYPE_PNG);
        local oDisabled = wx.wxBitmap(pIcons..sIcon.."Disabled.png", wx.wxBITMAP_TYPE_PNG);
        assert(oBitmap:IsOk() and oDisabled:IsOk(), "Cannot load control icon: "..sIcon);
        local oButton = wx.wxBitmapButton(dPanel, wx.wxID_ANY, oBitmap);
        oButton:SetBitmapDisabled(oDisabled);
        oButton:SetLabel(sLabel); oButton:SetName(sLabel); oButton:SetToolTip(sLabel);
        return oButton;
    end
    local tStackButtons = {};
    for _, sLabel in ipairs({"Stack", "Unstack", "Unstack All", "Redraw Stack"}) do
        tStackButtons[sLabel] = readableButton(sLabel);
    end
    local oNew          = readableButton("New");
    local oColumns      = readableButton("Columns...");
    local oReprocess    = readableButton("Reprocess Row");
    local oSave         = readableButton("Save");
    local oOrder        = not bFinal and readableButton("Sort Order...");
    if (oOrder) then oOrder:SetToolTip("Choose how to order cards when you save this set."); end
    local oInfo         = readableButton("Info");
    oInfo:SetToolTip("Card Set Info - compare counts and percentages by column for all cards, including hidden rows.");
    local oEditCode     = readableButton("Edit Code");
    local oExportType = wx.wxChoice(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {"PNG", "Atlas", "CSV", "JSON", "Lua", "HTML", "ZIP"}); oExportType:SetSelection(0);
    local oExportOptions = readableButton("Export Options");
    local tExportButtons = {};
    for _, sScope in ipairs({"Filtered", "Selected", "All"}) do tExportButtons[sScope] = readableButton("Export "..sScope); end
    local oWindowState  = WindowState.bind(dFrame, bFinal and "FinalData" or "BaseData");
    local bRefreshing   = false;
    local bClosed       = false;
    local tLastVisible  = nil;
    local tLastHeaders  = nil;
    local sLastColors   = nil;
    local nLastSelected = nil;
    local tCellValues   = {};
    local oScrollTimer;
    local oTextEditTimer = wx.wxTimer(dFrame, wx.wxNewId());
    local tDoubleClickText;
    local sExportStatus = "";
    local unregisterExportStatus;
    local tColumns = {};
    local tControls = {};
    local tActiveControls = {};
    local tGridColors;
    local fPlaceControls;
    local nLabelDigits = 0;
    local nActiveRow;
    local bScrollbarDrag = false;
    local bGridMouseDown = false;

    dFrame:SetMinSize(wx.wxSize(700, 400));
    dFrame:CreateStatusBar();
    oGrid:CreateGrid(0, 0);
    local nDefaultRowHeight = oGrid:GetDefaultRowSize();
    oGrid:SetDefaultCellOverflow(false);
    oGrid:DisableDragRowSize();
    oGrid:EnableEditing(not bFinal and type(tSession.options.onEdit) == "function");
    oSort:SetToolTip("Temporary view only. Shift-click column headers to add or reverse sort priorities.");
    oSearch:SetToolTip("Search all columns in this window.");
    oFilterText:SetToolTip("Keep rows whose selected column contains this text.");


    for _, tControl in ipairs({{"Search", oSearch},
        {"Filter", oFilterColumn}, {"Contains", oFilterText}, {"Sort", oSort}}) do
        oTools:Add(wx.wxStaticText(dPanel, wx.wxID_ANY, tControl[1]), 0,
            wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
        oTools:Add(tControl[2], 1, wx.wxALL, 4);
    end

    oTools:Add(oDescending, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
    oLeftActions:Add(oNew, 0, wx.wxALL, 4);

    if (not bFinal) then
        oLeftActions:Add(oColumns, 0, wx.wxALL, 4);
    else
        oColumns:Hide();
    end

    oLeftActions:Add(oReprocess, 0, wx.wxALL, 4);

    if (not bFinal) then
        oLeftActions:Add(oSave, 0, wx.wxALL, 4);
        oLeftActions:Add(oOrder, 0, wx.wxALL, 4);
        oLeftActions:Add(oEditCode, 0, wx.wxALL, 4);
    else
        oSave:Hide();
        oEditCode:Hide();
    end

    oLeftActions:Add(oInfo, 0, wx.wxALL, 4);
    oActionLine:Add(oLeftActions, 0); oActionLine:AddStretchSpacer();
    oExportActions:Add(wx.wxStaticLine(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(2, 24), wx.wxLI_VERTICAL), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 6);
    for _, sLabel in ipairs({"Stack", "Unstack", "Unstack All", "Redraw Stack"}) do oExportActions:Add(tStackButtons[sLabel], 0, wx.wxALL, 4); end
    oExportActions:Add(wx.wxStaticLine(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(2, 24), wx.wxLI_VERTICAL), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 6);
    oExportActions:Add(oExportType, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
    oExportActions:Add(oExportOptions, 0, wx.wxALL, 4);
    oExportActions:Add(wx.wxStaticLine(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(2, 24), wx.wxLI_VERTICAL), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 6);
    for _, sScope in ipairs({"Filtered", "Selected", "All"}) do oExportActions:Add(tExportButtons[sScope], 0, wx.wxALL, 4); end
    oActionLine:Add(oExportActions, 0); oActions:Add(oActionLine, 0, wx.wxEXPAND);
    local bExportWrapped = false;
    dPanel:Connect(wx.wxEVT_SIZE, function(oEvent)
        local bWrap = dPanel:GetClientSize():GetWidth() < oLeftActions:GetMinSize():GetWidth() + oExportActions:GetMinSize():GetWidth() + 16;
        if (bWrap ~= bExportWrapped) then
            if (bWrap) then oActionLine:Detach(oExportActions); oActions:Add(oExportActions, 0, wx.wxALIGN_RIGHT);
            else oActions:Detach(oExportActions); oActionLine:Add(oExportActions, 0); end
            bExportWrapped = bWrap; dPanel:Layout();
        end
        oEvent:Skip();
    end);
    oLayout:Add(oTools, 0, wx.wxEXPAND + wx.wxALL, 4);
    oLayout:Add(oGrid, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 8);
    oLayout:Add(oActions, 0, wx.wxEXPAND + wx.wxALL, 4);
    dPanel:SetSizer(oLayout);
    local oFrameLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    oFrameLayout:Add(dPanel, 1, wx.wxEXPAND);
    dFrame:SetSizer(oFrameLayout);
    dFrame:Layout();

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.protect
    @desc Wraps a grid action and reports failures through the error service.
    @param any fAction Action.
    @vis private
    !]]
    local function protect(fAction)
        return function(...)
            local tArguments = table.pack(...);
            local bOK, sError = xpcall(function()
                fAction(table.unpack(tArguments, 1, tArguments.n));
            end, debug.traceback);

            if (not bOK) then
                require("Errors").report(sError);
            end
        end
    end

    for sLabel, sAction in pairs({Stack = "add", Unstack = "remove", ["Unstack All"] = "clear", ["Redraw Stack"] = "redraw"}) do
        tStackButtons[sLabel]:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
            if (oGrid:IsCellEditControlEnabled()) then oGrid:SaveEditControlValue(); oGrid:DisableCellEditControl(); end
            tSession.changeStack(sAction);
        end));
    end

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.paintRowLabels
    @desc Paints only the native row-label window, retaining grid scrolling and click handling. Stacked source rows have an accent and the same Stack SVG raster as the toolbar; cell colors remain untouched.
    !]]
    local oRowLabels = oGrid:GetGridRowLabelWindow();
    local pStackIcon = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."../../Images/Controls/StackSmall.png";
    local oStackIcon = wx.wxBitmap(pStackIcon, wx.wxBITMAP_TYPE_PNG);
    assert(oStackIcon:IsOk(), "Cannot load stack row indicator.");
    oRowLabels:Connect(wx.wxEVT_PAINT, protect(function()
        local oDC = wx.wxPaintDC(oRowLabels);
        local tColors = GridStyle.get();
        local oBackground = wx.wxBrush(wx.wxColour(tColors.index));
        local oAccent = wx.wxBrush(wx.wxColour("#B9DDF7"));
        local oSelected = wx.wxBrush(wx.wxColour("#8EBBE8"));
        local oBorder = wx.wxPen(oGrid:GetGridLineColour(), 1, wx.wxPENSTYLE_SOLID);
        oDC:SetBackground(oBackground); oDC:Clear();
        oDC:SetFont(oGrid:GetLabelFont()); oDC:SetPen(oBorder);
        local nWidth, nHeight = oRowLabels:GetClientSize():GetWidth(), oRowLabels:GetClientSize():GetHeight();
        if (oGrid:GetNumberCols() > 0) then
            local _, nTop = oGrid:CalcUnscrolledPosition(0, 0);
            local nFirstRow, nLastRow = oGrid:YToRow(nTop), oGrid:YToRow(nTop + math.max(0, nHeight - 1));
            if (nFirstRow < 0 or nHeight <= 0) then nFirstRow = #tSession.visible; end
            if (nLastRow < 0) then nLastRow = #tSession.visible - 1; end
            for nVisible = nFirstRow + 1, math.min(nLastRow + 1, #tSession.visible) do
                local nSource = tSession.visible[nVisible];
                local oRect = oGrid:CellToRect(nVisible - 1, 0);
                local nX, nY = oGrid:CalcScrolledPosition(0, oRect:GetY());
                local nRowHeight = oGrid:GetRowSize(nVisible - 1);
                if (nY + nRowHeight >= 0 and nY < nHeight) then
                    local bStacked = tSession.isStacked(nSource) ~= nil;
                    local bSelected = nSource == tSession.selected;
                    oDC:SetBrush(bSelected and oSelected or bStacked and oAccent or oBackground);
                    oDC:DrawRectangle(0, nY, nWidth, nRowHeight);
                    oDC:SetTextForeground(wx.wxColour((bSelected or bStacked) and "#17344A" or tColors.indexText));
                    local sLabel = tostring(nSource);
                    local nTextWidth, nTextHeight = oDC:GetTextExtent(sLabel);
                    oDC:DrawText(sLabel, math.max(20, nWidth - nTextWidth - 6), nY + math.floor((nRowHeight - nTextHeight) / 2));
                    if (bStacked) then oDC:DrawBitmap(oStackIcon, 3, nY + math.floor((nRowHeight - 14) / 2), true); end
                end
            end
        end
        oDC:delete(); oBorder:delete(); oSelected:delete(); oAccent:delete(); oBackground:delete();
    end));

    local oGridWindow = oGrid:GetGridWindow();
    local sToolTip = "";
    local function fClearToolTip()
        if (sToolTip ~= "") then
            oGridWindow:UnsetToolTip();
            sToolTip = "";
        end
    end
    -- Scrollbar gestures must not enter the grid's native mouse-selection path.
    local function fScrollbarDrag(bDragging)
        if (bScrollbarDrag == bDragging) then return; end
        bScrollbarDrag = bDragging;
        bGridMouseDown = false;
        fClearToolTip();
        if (fPlaceControls) then fPlaceControls(); end
    end
    local function fSuppressDrag(oEvent)
        if (oEvent:LeftIsDown() and not bGridMouseDown) then fScrollbarDrag(true); end
        if (bScrollbarDrag) then fClearToolTip(); return true; end
        return false;
    end
    for _, oWindow in ipairs({oGridWindow, oRowLabels, oGrid:GetGridColLabelWindow()}) do
        oWindow:Connect(wx.wxEVT_LEFT_DOWN, function(oEvent)
            if (bScrollbarDrag) then return; end
            bGridMouseDown = true;
            oEvent:Skip();
        end);
        oWindow:Connect(wx.wxEVT_LEFT_UP, function(oEvent)
            bGridMouseDown = false;
            if (bScrollbarDrag) then fScrollbarDrag(false); return; end
            oEvent:Skip();
        end);
        oWindow:Connect(wx.wxEVT_MOUSE_CAPTURE_LOST, function(oEvent)
            bGridMouseDown = false;
            if (not wx.wxGetMouseState():LeftIsDown()) then fScrollbarDrag(false); end
            oEvent:Skip();
        end);
        if (oWindow ~= oGridWindow) then
            oWindow:Connect(wx.wxEVT_MOTION, function(oEvent)
                if (not fSuppressDrag(oEvent)) then oEvent:Skip(); end
            end);
        end
    end
    oGrid:Connect(wx.wxEVT_SCROLLWIN_THUMBTRACK, function(oEvent)
        fScrollbarDrag(true);
        oEvent:Skip();
    end);
    oGrid:Connect(wx.wxEVT_SCROLLWIN_THUMBRELEASE, function(oEvent)
        if (not wx.wxGetMouseState():LeftIsDown()) then fScrollbarDrag(false); end
        oEvent:Skip();
    end);
    oGrid:Connect(wx.wxEVT_MOUSE_CAPTURE_LOST, function(oEvent)
        bGridMouseDown = false;
        if (not wx.wxGetMouseState():LeftIsDown()) then fScrollbarDrag(false); end
        oEvent:Skip();
    end);
    -- Measure the displayed cell with its own font; clipped text is available only on hover.
    oGridWindow:Connect(wx.wxEVT_MOTION, protect(function(oEvent)
        if (fSuppressDrag(oEvent)) then return; end
        local sText = "";
        if (not oGrid:IsCellEditControlEnabled()) then
            local nX, nY = oGrid:CalcUnscrolledPosition(oEvent:GetX(), oEvent:GetY());
            local nColumn, nRow = oGrid:XToCol(nX), oGrid:YToRow(nY);
            if (nRow >= 0 and nColumn >= 0 and nRow < oGrid:GetNumberRows() and nColumn < oGrid:GetNumberCols()) then
                local sValue = oGrid:GetCellValue(nRow, nColumn);
                local tColumn = tColumns[tSession.headers[nColumn + 1]];
                if (not bFinal and tColumn) then
                    local bValid, sReason = CSV.checkCell(tColumn, sValue);
                    if (not bValid) then sText = sReason.." Correct this value manually in Data.csv."; end
                    if (sValue == "" and (tColumn.Type == "TOGGLE" or tColumn.Type == "CHECKLIST")) then
                        sText = sText.." Empty: left-click selects only; right-click restores the configured off value.";
                    end
                end
                if (sValue ~= "") then
                    local oDC = wx.wxClientDC(oGridWindow);
                    oDC:SetFont(oGrid:GetCellFont(nRow, nColumn));
                    local sMeasured, nWidth, nHeight = oDC:GetMultiLineTextExtent(sValue);
                    oDC:delete();
                    if (nWidth > oGrid:GetColSize(nColumn) - 4 or nHeight > oGrid:GetRowSize(nRow) - 4) then
                        if (sText == "") then sText = sValue; end
                    end
                end
            end
        end
        if (sText ~= sToolTip) then
            fClearToolTip();
            if (sText ~= "") then oGridWindow:SetToolTip(sText); sToolTip = sText; end
        end
        oEvent:Skip();
    end));
    oGridWindow:Connect(wx.wxEVT_LEAVE_WINDOW, function(oEvent)
        fClearToolTip();
        oEvent:Skip();
    end);
    oGridWindow:Connect(wx.wxEVT_MOUSEWHEEL, function(oEvent)
        fClearToolTip();
        oEvent:Skip();
    end);

    oNew:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
        local nCount = require("Windows.NewCards").Show(dFrame);

        if (nCount) then tSession.addCards(nCount); end
    end));
    oColumns:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
        require("Windows.Columns").Show(dFrame, tSession);
    end));

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.fCommitControl
    @desc Restores native control state from the source model after a rejected edit as well as after a successful edit.
    !]]
    local function fCommitControl(nSource, sHeader, sValue)
        local bOK, sError = pcall(tSession.edit, nSource, sHeader, sValue);
        fPlaceControls();
        assert(bOK, sError);
    end

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.fEditControl
    @desc Opens a custom cell editor with explicit Apply, Clear and Cancel actions. A modal editing guard prevents live replacement during the draft. Existing malformed values require manual CSV correction.
    !]]
    local function fEditControl(nSource, sHeader)
        local tColumn = tColumns[sHeader];
        local sValue = tSession.base[nSource][sHeader];
        local bValid = CSV.checkCell(tColumn, sValue);
        if (sValue ~= "" and not bValid) then return; end
        local dDialog = wx.wxDialog(dFrame, wx.wxID_ANY, sHeader.." — Row "..nSource, wx.wxDefaultPosition, wx.wxSize(520, 360), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
        local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
        local oInput, oPicker, oAlpha, oList;
        local sType = tColumn.Type;
        local _, _, vParsed = CSV.checkCell(tColumn, sValue);
        if (sType == "MULTISELECT") then
            oList = wx.wxCheckListBox(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tColumn.Choices);
            local tSelected = {};
            for _, sChoice in ipairs(vParsed or {}) do tSelected[sChoice] = true; end
            for nIndex, sChoice in ipairs(tColumn.Choices) do oList:Check(nIndex - 1, tSelected[sChoice] == true); end
            oLayout:Add(oList, 1, wx.wxEXPAND + wx.wxALL, 12);
        else
            local sHint = sType == "COLOR" and "R,G,B,A (integer channels 0–255)" or sType == "IMAGE" and "Resource-relative image path" or sType == "SPINNER" and (tColumn.NumberType == "INTEGER" and "Integer; blank is not zero" or "Finite number; blank is not zero") or "Text";
            oLayout:Add(wx.wxStaticText(dDialog, wx.wxID_ANY, sHint), 0, wx.wxALL, 12);
            oInput = wx.wxTextCtrl(dDialog, wx.wxID_ANY, sValue, wx.wxDefaultPosition, wx.wxDefaultSize, sType == "MULTILINE" and wx.wxTE_MULTILINE or 0);
            oLayout:Add(oInput, sType == "MULTILINE" and 1 or 0, wx.wxEXPAND + wx.wxALL, 12);
            if (sType == "SPINNER") then
                local oSpin = wx.wxSpinButton(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxSP_VERTICAL);
                oSpin:SetRange(-1, 1); oSpin:SetValue(0);
                for _, tEvent in ipairs({{wx.wxEVT_SCROLL_LINEUP, 1}, {wx.wxEVT_SCROLL_LINEDOWN, -1}}) do
                    local nDelta = tEvent[2];
                    oSpin:Connect(tEvent[1], function(oEvent)
                        local sDraft = oInput:GetValue();
                        local bOK, _, nValue = CSV.checkCell(tColumn, sDraft);
                        if (sDraft ~= "" and bOK) then oInput:ChangeValue(tostring(nValue + nDelta)); end
                        oSpin:SetValue(0); oEvent:Veto();
                    end);
                end
                oLayout:Add(oSpin, 0, wx.wxLEFT, 12);
            elseif (sType == "COLOR") then
                local tColor = vParsed or {255, 255, 255, 255};
                oPicker = wx.wxColourPickerCtrl(dDialog, wx.wxID_ANY, wx.wxColour(tColor[1], tColor[2], tColor[3]));
                oAlpha = wx.wxTextCtrl(dDialog, wx.wxID_ANY, sValue ~= "" and tostring(tColor[4]) or "");
                oLayout:Add(oPicker, 0, wx.wxALL, 12);
                oLayout:Add(wx.wxStaticText(dDialog, wx.wxID_ANY, "Alpha (0–255)"), 0, wx.wxLEFT, 12);
                oLayout:Add(oAlpha, 0, wx.wxEXPAND + wx.wxALL, 12);
                local function fColor()
                    local oColor = oPicker:GetColour();
                    oInput:ChangeValue(string.format("%d,%d,%d,%s", oColor:Red(), oColor:Green(), oColor:Blue(), oAlpha:GetValue()));
                end
                oPicker:Connect(wx.wxEVT_COMMAND_COLOURPICKER_CHANGED, fColor);
                oAlpha:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, fColor);
                oInput:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, function()
                    local sDraft = oInput:GetValue();
                    local bOK, _, tChannels = CSV.checkCell(tColumn, sDraft);
                    if (sDraft ~= "" and bOK) then
                        oPicker:SetColour(wx.wxColour(tChannels[1], tChannels[2], tChannels[3]));
                        oAlpha:ChangeValue(tostring(tChannels[4]));
                    elseif (sDraft == "") then oAlpha:ChangeValue(""); end
                end);
            elseif (sType == "IMAGE") then
                local oBrowse = wx.wxButton(dDialog, wx.wxID_ANY, "Browse…");
                oLayout:Add(oBrowse, 0, wx.wxLEFT + wx.wxBOTTOM, 12);
                oBrowse:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
                    local pRoot = FS.GetResourceRoot():gsub("\\", "/"):gsub("/+$", "");
                    local dFile = wx.wxFileDialog(dDialog, "Choose an image in the resource folder", pRoot, "", "Images|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.tif;*.tiff;*.webp|All files|*.*", wx.wxFD_OPEN + wx.wxFD_FILE_MUST_EXIST);
                    local nAnswer = dFile:ShowModal();
                    local pFile = dFile:GetPath():gsub("\\", "/");
                    dFile:Destroy();
                    if (nAnswer ~= wx.wxID_OK) then return; end
                    assert(pFile:sub(1, #pRoot + 1):lower() == (pRoot.."/"):lower(), "Choose an image inside the active resource folder.");
                    oInput:ChangeValue(pFile:sub(#pRoot + 2));
                end));
            end
        end
        local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oApply = wx.wxButton(dDialog, wx.wxID_OK, "Apply");
        local oClear = wx.wxButton(dDialog, wx.wxID_ANY, "Clear");
        local oCancel = wx.wxButton(dDialog, wx.wxID_CANCEL, "Cancel");
        for _, oButton in ipairs({oApply, oClear, oCancel}) do oButtons:Add(oButton, 0, wx.wxALL, 6); end
        oLayout:Add(oButtons, 0, wx.wxALIGN_RIGHT + wx.wxALL, 6);
        dDialog:SetSizer(oLayout); dDialog:CentreOnParent();
        local sResult;
        oApply:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            local sDraft;
            if (oList) then
                local tSelected = {};
                for nIndex, sChoice in ipairs(tColumn.Choices) do if (oList:IsChecked(nIndex - 1)) then tSelected[#tSelected + 1] = sChoice; end end
                sDraft = #tSelected > 0 and CSV.writeChoices(tSelected) or "";
            else sDraft = oInput:GetValue(); end
            local bOK, sReason = CSV.checkCell(tColumn, sDraft);
            if (sDraft ~= "" and not bOK) then wx.wxMessageBox(sReason, "Invalid value", wx.wxOK + wx.wxICON_ERROR, dDialog); return; end
            sResult = sDraft; dDialog:EndModal(wx.wxID_OK);
        end);
        oClear:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() sResult = ""; dDialog:EndModal(wx.wxID_OK); end);
        tSession.editing = true;
        local bOK, sError = pcall(function() dDialog:ShowModal(); end);
        tSession.editing = false; dDialog:Destroy();
        assert(bOK, sError);
        if (sResult ~= nil) then fCommitControl(nSource, sHeader, sResult); end
    end

    -- Native child controls occupy only visible cells. Ghosted binary controls stay
    -- enabled to receive right-click, but consume left-click before native toggling.
    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.fPlaceControls
    @desc Places a native control only over the active custom cell. Inactive cells use grid rendering; scrolling never changes source values.
    !]]
    fPlaceControls = function()
        if (bClosed or bFinal) then return; end
        if (oGrid:IsCellEditControlEnabled()) then oTextEditTimer:Start(1, true); end
        local tColors = tGridColors or GridStyle.get();
        local tVisibleControls, tChoices = {}, {};
        local nWidth, nHeight = oGridWindow:GetClientSize():GetWidth(), oGridWindow:GetClientSize():GetHeight();
        local nLeft, nTop = oGrid:CalcUnscrolledPosition(0, 0);
        local nFirstRow, nLastRow = oGrid:YToRow(nTop), oGrid:YToRow(nTop + math.max(0, nHeight - 1));
        local nFirstColumn, nLastColumn = oGrid:XToCol(nLeft), oGrid:XToCol(nLeft + math.max(0, nWidth - 1));
        if (nFirstRow < 0 or nHeight <= 0) then nFirstRow = #tSession.visible; end
        if (nLastRow < 0) then nLastRow = #tSession.visible - 1; end
        if (nFirstColumn < 0 or nWidth <= 0) then nFirstColumn = #tSession.headers; end
        if (nLastColumn < 0) then nLastColumn = #tSession.headers - 1; end
        local nActiveColumn = tSession.column - 1;
        nFirstRow = math.max(nFirstRow, nActiveRow or #tSession.visible);
        nLastRow = math.min(nLastRow, nActiveRow or -1);
        nFirstColumn = math.max(nFirstColumn, nActiveColumn);
        nLastColumn = math.min(nLastColumn, nActiveColumn);
        if (bScrollbarDrag) then nLastRow = -1; end
        for nVisible = nFirstRow + 1, math.min(nLastRow + 1, #tSession.visible) do
            local nSource = tSession.visible[nVisible];
            for nColumn = nFirstColumn + 1, math.min(nLastColumn + 1, #tSession.headers) do
                local sHeader = tSession.headers[nColumn];
                local tColumn = tColumns[sHeader];
                local sType = tColumn and tColumn.Type or "TEXT";
                if (sType ~= "TEXT" and sType ~= "CODE") then
                    local sValue = tSession.base[nSource][sHeader];
                    local bValid, sReason = CSV.checkCell(tColumn, sValue);
                    local oRect = oGrid:CellToRect(nVisible - 1, nColumn - 1);
                    local nX, nY = oGrid:CalcScrolledPosition(oRect:GetX(), oRect:GetY());
                    if ((bValid or sValue == "") and nX + oRect:GetWidth() > 0 and nY + oRect:GetHeight() > 0 and nX < nWidth and nY < nHeight) then
                        local sKey = nVisible..":"..nColumn;
                        local tControl = tControls[sKey];
                        tActiveControls[sKey] = nil;
                        if (tControl and (tControl.type ~= sType or tControl.header ~= sHeader)) then tControl.window:Destroy(); tControls[sKey] = nil; tControl = nil; end
                        -- Reuse an offscreen control before allocating another native child window.
                        if (not tControl) then
                            for sOldKey, tCached in pairs(tControls) do
                                if (tCached.type == sType and tCached.header == sHeader and
                                    (tCached.row < nFirstRow + 1 or tCached.row > nLastRow + 1 or
                                     tCached.column < nFirstColumn + 1 or tCached.column > nLastColumn + 1)) then
                                    tControl = tCached;
                                    tControls[sOldKey], tActiveControls[sOldKey] = nil, nil;
                                    tControls[sKey] = tControl;
                                    break;
                                end
                            end
                        end
                        if (tControl) then tControl.row, tControl.column = nVisible, nColumn; end
                        local bBinary = sType == "TOGGLE" or sType == "CHECKLIST";
                        if (not tControl) then
                            local oControl;
                            if (sType == "CHECKLIST") then oControl = wx.wxCheckBox(oGridWindow, wx.wxID_ANY, "");
                            elseif (sType == "TOGGLE") then oControl = wx.wxToggleButton(oGridWindow, wx.wxID_ANY, "");
                            elseif (sType == "DROPDOWN") then oControl = wx.wxChoice(oGridWindow, wx.wxID_ANY);
                            else oControl = wx.wxButton(oGridWindow, wx.wxID_ANY, ""); end
                            tControl = {window = oControl, type = sType, header = sHeader, row = nVisible, column = nColumn}; tControls[sKey] = tControl;
                            oControl:Connect(wx.wxEVT_LEFT_DOWN, protect(function(oEvent)
                                tSession.select(tSession.visible[tControl.row], tControl.column);
                                if (not bBinary or tSession.base[tSession.visible[tControl.row]][sHeader] ~= "") then oEvent:Skip(); end
                            end));
                            if (bBinary) then
                                oControl:Connect(wx.wxEVT_RIGHT_DOWN, protect(function()
                                    local nRow = tSession.visible[tControl.row];
                                    tSession.select(nRow, tControl.column);
                                    fCommitControl(nRow, sHeader, tSession.base[nRow][sHeader] == "" and tColumns[sHeader].Off or "");
                                end));
                                oControl:Connect(wx.wxEVT_CHAR_HOOK, function(oEvent)
                                    local nKey = oEvent:GetKeyCode();
                                    if (tSession.base[tSession.visible[tControl.row]][sHeader] ~= "" or (nKey ~= 32 and nKey ~= 13)) then oEvent:Skip(); end
                                end);
                            end
                            local nEvent = sType == "CHECKLIST" and wx.wxEVT_COMMAND_CHECKBOX_CLICKED or sType == "TOGGLE" and wx.wxEVT_COMMAND_TOGGLEBUTTON_CLICKED or sType == "DROPDOWN" and wx.wxEVT_COMMAND_CHOICE_SELECTED or wx.wxEVT_COMMAND_BUTTON_CLICKED;
                            oControl:Connect(nEvent, protect(function()
                                local nRow, tSettings = tSession.visible[tControl.row], tColumns[sHeader];
                                local sChoice = sType == "DROPDOWN" and oControl:GetStringSelection() or nil;
                                tSession.select(nRow, tControl.column);
                                local sCurrent = tSession.base[nRow][sHeader];
                                if (bBinary) then
                                    if (sCurrent ~= "") then fCommitControl(nRow, sHeader, sCurrent == tSettings.On and tSettings.Off or tSettings.On);
                                    else oControl:SetValue(false); end
                                elseif (sType == "DROPDOWN") then fCommitControl(nRow, sHeader, sChoice);
                                else fEditControl(nRow, sHeader); end
                            end));
                        end
                        local oControl = tControl.window;
                        local nControlWidth, nControlHeight = math.max(1, oRect:GetWidth() - 2), math.max(1, oRect:GetHeight() - 2);
                        -- Native scrolling already moves child windows; compare their actual geometry.
                        local nControlX, nControlY = oControl:GetPositionXY();
                        local nCurrentWidth, nCurrentHeight = oControl:GetSizeWH();
                        if (nControlX ~= nX + 1 or nControlY ~= nY + 1 or nCurrentWidth ~= nControlWidth or nCurrentHeight ~= nControlHeight) then
                            oControl:SetSize(nX + 1, nY + 1, nControlWidth, nControlHeight);
                        end
                        if (bBinary) then
                            local bValue = sValue ~= "" and sValue == tColumn.On;
                            if (oControl:GetValue() ~= bValue) then oControl:SetValue(bValue); end
                            local sLabel = sValue == "" and (sType == "TOGGLE" and "Off (empty)" or "Empty") or sType == "TOGGLE" and (sValue == tColumn.On and "On" or "Off") or "";
                            if (tControl.label ~= sLabel) then oControl:SetLabel(sLabel); tControl.label = sLabel; end
                        elseif (sType == "DROPDOWN") then
                            local sChoices = tChoices[sHeader] or CSV.writeChoices(tColumn.Choices);
                            tChoices[sHeader] = sChoices;
                            if (tControl.choices ~= sChoices) then
                                oControl:Clear(); oControl:Append("");
                                for _, sChoice in ipairs(tColumn.Choices) do oControl:Append(sChoice); end
                                tControl.choices = sChoices;
                            end
                            if (sValue == "") then
                                if (oControl:GetSelection() ~= 0) then oControl:SetSelection(0); end
                            elseif (oControl:GetStringSelection() ~= sValue) then oControl:SetStringSelection(sValue); end
                        else
                            local sLabel = sValue == "" and (sType.."…") or sValue:gsub("[\r\n]", " ");
                            if (tControl.label ~= sLabel) then oControl:SetLabel(sLabel); tControl.label = sLabel; end
                        end
                        local sForeground = sValue == "" and "#888888" or "#202020";
                        local sBackground = not bValid and "#FFB6B6" or sValue == "" and tColumn.EmptyColor or "#FFFFFF";
                        if (sType == "DROPDOWN") then
                            sForeground = sValue == "" and "#888888" or (nVisible % 2 == 1 and tColors.primaryText or tColors.secondaryText);
                            sBackground = not bValid and "#FFB6B6" or sValue == "" and tColumn.EmptyColor or (nVisible % 2 == 1 and tColors.primary or tColors.secondary);
                        end
                        if (tControl.foreground ~= sForeground or tControl.background ~= sBackground or tControl.value ~= sValue) then
                            oControl:SetForegroundColour(wx.wxColour(sForeground));
                            oControl:SetBackgroundColour(wx.wxColour(sBackground));
                            oControl:Refresh(false);
                            tControl.foreground, tControl.background, tControl.value = sForeground, sBackground, sValue;
                        end
                        local sTip = not bValid and (sReason.." ") or "";
                        if (bBinary) then sTip = sTip..(sValue == "" and "Empty: left-click selects only. Right-click restores off." or "Left-click toggles. Right-click clears to empty.");
                        else sTip = sTip..(sValue == "" and "Empty. " or sValue.."\n").."Click to edit; clear to leave blank."; end
                        if (tControl.tip ~= sTip) then oControl:SetToolTip(sTip); tControl.tip = sTip; end
                        tVisibleControls[sKey] = tControl;
                        if (not oControl:IsShown()) then oControl:Show(); end
                    end
                end
            end
        end
        for _, tControl in pairs(tActiveControls) do tControl.window:Hide(); end
        tActiveControls = tVisibleControls;
    end

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.refresh
    @desc Rebuilds grid values and controls from the shared session while preserving source-row identity.
    @vis private
    !]]
    local function refresh()
        if (bClosed) then
            return;
        end
        fClearToolTip();
        local sCardSetName = tSession.options.getCardSetName and tSession.options.getCardSetName() or "";
        dFrame:SetTitle(sTitle..(sCardSetName ~= "" and (" - "..sCardSetName) or ""));

        bRefreshing = true;
        tColumns = tSession.options.onGetColumnTypes and #tSession.headers > 0 and tSession.options.onGetColumnTypes() or {};
        oGrid:BeginBatch();

        local nRows, nColumns = #tSession.visible, #tSession.headers;
        local nOldRows, nOldColumns = oGrid:GetNumberRows(), oGrid:GetNumberCols();

        -- Fit source IDs while retaining the stack icon's existing left margin.
        local nDigits = #tostring(math.max(1, #tSession.base));
        if (nDigits ~= nLabelDigits) then
            local oDC = wx.wxClientDC(oRowLabels);
            oDC:SetFont(oGrid:GetLabelFont());
            local nDigitWidth = 0;
            for nDigit = 0, 9 do
                local nWidth = oDC:GetTextExtent(tostring(nDigit));
                nDigitWidth = math.max(nDigitWidth, nWidth);
            end
            oDC:delete();
            oGrid:SetRowLabelSize(20 + nDigits * nDigitWidth + 6);
            nLabelDigits = nDigits;
        end

        if (nOldRows > nRows) then oGrid:DeleteRows(nRows, nOldRows - nRows); end
        if (nOldRows < nRows) then oGrid:AppendRows(nRows - nOldRows); end
        if (nOldColumns > nColumns) then oGrid:DeleteCols(nColumns, nOldColumns - nColumns); end
        if (nOldColumns < nColumns) then oGrid:AppendCols(nColumns - nOldColumns); end

        -- Allow the native choice height, one-pixel control margins and grid line.
        local nRowHeight = nDefaultRowHeight;
        if (not bFinal) then
            for _, sHeader in ipairs(tSession.headers) do
                if (tColumns[sHeader] and tColumns[sHeader].Type == "DROPDOWN") then
                    nRowHeight = math.max(nRowHeight, oFilterColumn:GetBestSize():GetHeight() + 3);
                    break;
                end
            end
        end
        if (oGrid:GetDefaultRowSize() ~= nRowHeight) then oGrid:SetDefaultRowSize(nRowHeight, true); end

        local tRows = bFinal and tSession.final or tSession.base;
        local nSelected;

        local tColors        = GridStyle.get();
        tGridColors = tColors;
        local sColors        = table.concat({tColors.primary, tColors.secondary, tColors.primaryText, tColors.secondaryText, tColors.index, tColors.indexText}, "|");
        local bColorsChanged = sColors ~= sLastColors;

        oGrid:SetLabelBackgroundColour(wx.wxColour(tColors.index));
        oGrid:SetLabelTextColour(wx.wxColour(tColors.indexText));

        local bViewChanged = tLastVisible ~= tSession.visible;
        local bHeadersChanged = tLastHeaders ~= tSession.headers;

        for nColumn, sHeader in ipairs(tSession.headers) do
            local bColumnChanged = bHeadersChanged or nOldRows ~= nRows;
            if (bHeadersChanged or bViewChanged) then
                local sLabel = sHeader;
                if (tSession.source == sSource and #tSession.additionalSort > 0) then
                    if (sHeader == tSession.sortColumn) then sLabel = sHeader..(tSession.descending and "  1↓" or "  1↑"); end
                    for nIndex, tKey in ipairs(tSession.additionalSort) do
                        if (sHeader == tKey.column) then sLabel = sHeader.."  "..(nIndex + 1)..(tKey.descending and "↓" or "↑"); end
                    end
                end
                oGrid:SetColLabelValue(nColumn - 1, sLabel);
            end

            for nVisible, nSource in ipairs(tSession.visible) do
                if (bViewChanged or bHeadersChanged) then
                    local tValues = tCellValues[nVisible] or {};
                    local sValue = tRows[nSource][sHeader];
                    if (bHeadersChanged or oGrid:GetCellValue(nVisible - 1, nColumn - 1) ~= sValue) then
                        oGrid:SetCellValue(nVisible - 1, nColumn - 1, sValue);
                        tValues[nColumn] = sValue;
                        bColumnChanged = true;
                    end
                    tCellValues[nVisible] = tValues;
                    if (nColumn == 1) then oGrid:SetRowLabelValue(nVisible - 1, tostring(nSource)); end
                end

                -- Preference changes repaint both views without rebuilding their data.
                if (bColorsChanged or bHeadersChanged or bViewChanged or nVisible > nOldRows) then
                    local tColumn = tColumns[sHeader];
                    local sValue = tRows[nSource][sHeader];
                    local bCustom = not bFinal and tColumn and tColumn.Type ~= "TEXT" and tColumn.Type ~= "CODE";
                    local bValid = not bCustom or CSV.checkCell(tColumn, sValue);
                    local sBackground = not bValid and "#FFB6B6" or bCustom and sValue == "" and tColumn.EmptyColor or (nVisible % 2 == 1 and tColors.primary or tColors.secondary);
                    oGrid:SetReadOnly(nVisible - 1, nColumn - 1, bFinal or bCustom or tSession.codeColumns[sHeader] ~= nil or type(tSession.options.onEdit) ~= "function");
                    oGrid:SetCellBackgroundColour(nVisible - 1, nColumn - 1,
                        wx.wxColour(sBackground));
                    oGrid:SetCellTextColour(nVisible - 1, nColumn - 1,
                        wx.wxColour(nVisible % 2 == 1 and tColors.primaryText or tColors.secondaryText));
                end

                if (nSource == tSession.selected) then nSelected = nVisible - 1; end
            end
            if (bColumnChanged) then
                if (tSession.codeColumns[sHeader]) then
                    oGrid:AutoSizeColLabelSize(nColumn - 1);
                else
                    oGrid:AutoSizeColumn(nColumn - 1, false);
                end
                if (not bFinal and tColumns[sHeader] and tColumns[sHeader].Type ~= "TEXT" and tColumns[sHeader].Type ~= "CODE") then
                    oGrid:SetColSize(nColumn - 1, math.max(110, math.min(300, oGrid:GetColSize(nColumn - 1))));
                end
            end
        end

        for nRow = nRows + 1, #tCellValues do tCellValues[nRow] = nil; end

        if (bViewChanged or bHeadersChanged or nSelected == nil) then oGrid:ClearSelection(); end
        oGrid:SetCellHighlightPenWidth(0);
        oGrid:SetCellHighlightROPenWidth(0);
        oRowLabels:Refresh(false);

        -- Shared source identity remains correct after sorting and filtering.
        if ((bViewChanged or bHeadersChanged or nSelected ~= nLastSelected) and nSelected and nColumns > 0) then
            oGrid:SetGridCursor(nSelected, math.min(tSession.column, nColumns) - 1);
            oGrid:ClearSelection();
        end

        sLastColors, nLastSelected = sColors, nSelected;

        oGrid:EndBatch();
        if (bViewChanged or bHeadersChanged) then
        local bActive = tSession.source == sSource;
        oSearch:ChangeValue(bActive and tSession.search or "");
        oFilterText:ChangeValue(bActive and tSession.filterText or "");

        oDescending:SetValue(bActive and tSession.descending or false);
        if (bHeadersChanged) then
            oFilterColumn:Clear();
            oSort:Clear();
            oFilterColumn:Append("All columns");
            oSort:Append("Source order");
            for _, sHeader in ipairs(tSession.headers) do
                oFilterColumn:Append(sHeader);
                oSort:Append(sHeader);
            end
        end
        oFilterColumn:SetSelection(0);
        oSort:SetSelection(0);

        for nColumn, sHeader in ipairs(tSession.headers) do
            if (bActive and sHeader == tSession.filterColumn) then oFilterColumn:SetSelection(nColumn); end
            if (bActive and sHeader == tSession.sortColumn) then oSort:SetSelection(nColumn); end
        end
        end
        tLastVisible, tLastHeaders = tSession.visible, tSession.headers;

        local bStackAvailable = #tSession.headers > 0 and not tSession.editing and not tSession.exporting;
        local bStacked = tSession.isStacked(tSession.selected) ~= nil;
        tStackButtons.Stack:Enable(bStackAvailable and tSession.selected ~= nil and not bStacked);
        tStackButtons.Unstack:Enable(bStackAvailable and bStacked);
        tStackButtons["Unstack All"]:Enable(bStackAvailable and #tSession.stack > 0);
        tStackButtons["Redraw Stack"]:Enable(bStackAvailable and (#tSession.stack > 0 or tSession.previewRow ~= nil));
        local sHeader = tSession.headers[tSession.column];
        oEditCode:Enable(not bFinal and tSession.selected ~= nil and
            sHeader ~= nil and tSession.codeColumns[sHeader] ~= nil and type(tSession.options.onEdit) == "function");
        oNew:Enable(#tSession.headers > 0 and not tSession.editing and type(tSession.options.onStructure) == "function");
        oColumns:Enable(#tSession.headers > 0 and not tSession.editing and type(tSession.options.onStructure) == "function");
        oReprocess:Enable(tSession.selected ~= nil and type(tSession.options.onReprocess) == "function");
        oInfo:Enable(bStackAvailable);
        if (oOrder) then oOrder:Enable(bStackAvailable and type(tSession.options.onSortSettings) == "function"); end
        oSave:Enable(tSession.dirty and type(tSession.options.onSave) == "function");
        local tExport = tSession.options.exportContext and tSession.options.exportContext();
        local bExport = tExport ~= nil and not tSession.exporting and type(tSession.options.onExport) == "function";
        if (tExport) then
            local sSelected = require("Exporter").get("Atlas").load(tExport.info).selected;
            for nIndex, sType in ipairs(tExportTypes) do if (sType == sSelected) then oExportType:SetSelection(nIndex - 1); end; end
        end
        oExportType:Enable(bExport); oExportOptions:Enable(bExport);
        for sScope, oButton in pairs(tExportButtons) do oButton:Enable(bExport and (sScope == "All" and #tSession.base > 0 or sScope ~= "All" and nRows > 0)); end
        dFrame:SetStatusText(sExportStatus ~= "" and sExportStatus or (nRows.." of "..#tSession.base.." rows"..(bFinal and " | Read-only" or "")));
        bRefreshing = false;
        nActiveRow = nSelected;
        fPlaceControls();
    end

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.exportRows
    @desc Collects all, visible, or selected source rows and invokes the connected export callback.
    @param any sScope Scope.
    @vis private
    !]]
    local function exportRows(sScope)
        local tRows = {};
        if (sScope == "All") then for nRow = 1, #tSession.base do tRows[#tRows + 1] = nRow; end
        elseif (sScope == "Filtered") then for _, nRow in ipairs(tSession.visible) do tRows[#tRows + 1] = nRow; end
        else
            for nVisible, nRow in ipairs(tSession.visible) do
                local bSelected = false;
                for nColumn = 0, oGrid:GetNumberCols() - 1 do if (oGrid:IsInSelection(nVisible - 1, nColumn)) then bSelected = true; break; end end
                if (bSelected) then tRows[#tRows + 1] = nRow; end
            end
            if (#tRows == 0 and tSession.selected and oGrid:GetGridCursorRow() >= 0) then local nRow = tSession.visible[oGrid:GetGridCursorRow() + 1]; if (nRow) then tRows[1] = nRow; end end
        end
        return tRows;
    end
    oExportOptions:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
        if (tSession.exporting) then return; end
        local tContext = assert(tSession.options.exportContext(), "Load a card set first.");
        require("Windows.ExportOptions").show(dFrame, tContext.info, tContext.names, tContext.width, tContext.height, tExportTypes[oExportType:GetSelection() + 1]);
    end));
    oExportType:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, protect(function()
        if (tSession.exporting) then return; end
        local tContext = assert(tSession.options.exportContext(), "Load a card set first.");
        local tModel = require("Exporter").get("Atlas").model(tContext.info); tModel.options.selected = tExportTypes[oExportType:GetSelection() + 1]; tModel.saveOptions(tModel.options); tSession.refresh();
    end));
    for sScope, oButton in pairs(tExportButtons) do
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
            if (tSession.exporting) then return; end
            if (oGrid:IsCellEditControlEnabled()) then oGrid:SaveEditControlValue(); oGrid:DisableCellEditControl(); end
            local tContext = assert(tSession.options.exportContext(), "Load a card set first.");
            local tRows = exportRows(sScope); assert(#tRows > 0, "No selected cards to export.");
            local sType = tExportTypes[oExportType:GetSelection() + 1];
            local tExportModel = require("Exporter").get(sType).model(tContext.info);
            local pInitial = tExportModel.options.directory;

            -- Each card set keeps its destination; first use starts in the game exports folder.
            if (pInitial == "" or not wx.wxDirExists(pInitial)) then
                pInitial = FS.Game.Exports;
            end
            local oDialog = wx.wxDirDialog(dFrame, "Choose an empty folder for "..sType.." export", pInitial, wx.wxDD_DEFAULT_STYLE);
            local nResult = oDialog:ShowModal(); local pDirectory = oDialog:GetPath(); oDialog:Destroy();
            if (nResult ~= wx.wxID_OK) then return; end
            tExportModel.options.directory = pDirectory; tExportModel.saveOptions(tExportModel.options);
            local nCount = tSession.options.onExport(tRows, pDirectory, tExportModel.options);
            if (not tSession.options.subscribeExportStatus) then dFrame:SetStatusText("Exported "..nCount.." "..sType.." output files."); end
        end));
    end
    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.updateView
    @desc Copies search, filter, and sort controls into the session and refreshes the shared view.
    @vis private
    !]]
    local function updateView()
        if (bRefreshing) then return; end
        if (tSession.source ~= sSource or tSession.sortColumn ~= (tSession.headers[oSort:GetSelection()] or "")) then
            tSession.additionalSort = {};
        end
        tSession.search = oSearch:GetValue();
        tSession.source = sSource;
        tSession.filterColumn = tSession.headers[oFilterColumn:GetSelection()] or "";
        tSession.filterText = oFilterText:GetValue();
        tSession.sortColumn = tSession.headers[oSort:GetSelection()] or "";
        tSession.descending = oDescending:GetValue();
        tSession.refresh();
    end

    for _, oControl in ipairs({oSearch, oFilterText}) do
        oControl:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, protect(updateView));
    end
    for _, oControl in ipairs({oFilterColumn, oSort}) do
        oControl:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, protect(updateView));
    end
    oDescending:Connect(wx.wxEVT_COMMAND_CHECKBOX_CLICKED, protect(updateView));
    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.sortHeader
    @desc Selects a clicked column for sorting and toggles its direction when clicked again.
    @param any nColumn Column.
    @vis private
    !]]
    local function sortHeader(nColumn)
        -- Commit the native editor before sorting changes its visible row.
        if (oGrid:IsCellEditControlEnabled()) then
            oGrid:SaveEditControlValue();
            oGrid:DisableCellEditControl();
        end

        local sHeader = tSession.headers[nColumn + 1];
        if (not sHeader) then return; end
        if (wx.wxGetKeyState(wx.WXK_SHIFT) and tSession.source == sSource and tSession.sortColumn ~= "") then
            if (sHeader == tSession.sortColumn) then
                tSession.descending = not tSession.descending;
            else
                for _, tKey in ipairs(tSession.additionalSort) do
                    if (tKey.column == sHeader) then
                        tKey.descending = not tKey.descending;
                        tSession.refresh();
                        return;
                    end
                end
                table.insert(tSession.additionalSort, {column = sHeader, descending = false});
            end
            tSession.refresh();
            return;
        end
        tSession.additionalSort = {};
        local bDescending = tSession.source == sSource and tSession.sortColumn == sHeader and not tSession.descending;
        if (tSession.source ~= sSource) then
            tSession.search, tSession.filterColumn, tSession.filterText = "", "", "";
        end
        tSession.source, tSession.sortColumn, tSession.descending = sSource, sHeader, bDescending;
        tSession.refresh();
    end
    oGrid:Connect(wx.wxEVT_GRID_LABEL_LEFT_CLICK, protect(function(oEvent)
        if (bScrollbarDrag) then return; end
        if (oEvent:GetCol() < 0 and oEvent:GetRow() >= 0) then
            local nSource = tSession.visible[oEvent:GetRow() + 1];

            if (nSource) then
                tSession.select(nSource, 1);
            end
        else
            sortHeader(oEvent:GetCol());
        end
    end));
    oGrid:Connect(wx.wxEVT_GRID_CELL_LEFT_CLICK, protect(function(oEvent)
        if (bRefreshing or bScrollbarDrag) then return; end
        tDoubleClickText = nil;
        oTextEditTimer:Stop();
        local nRow, nColumn = oEvent:GetRow(), oEvent:GetCol();
        local nSource = tSession.visible[nRow + 1];
        if (not nSource) then return; end
        if (oGrid:IsCellEditControlEnabled()) then
            oGrid:SaveEditControlValue();
            oGrid:DisableCellEditControl();
        end
        tSession.select(nSource, nColumn + 1);
        oGrid:SetGridCursor(nRow, nColumn);
        oGrid:ClearSelection();
        local sHeader = tSession.headers[nColumn + 1];
        local tColumn = tColumns[sHeader];
        if (not bFinal and tColumn and tColumn.Type ~= "TEXT" and tColumn.Type ~= "CODE") then
            local sValue = tSession.base[nSource][sHeader];
            local bValid = CSV.checkCell(tColumn, sValue);
            if ((bValid or sValue == "") and tColumn.Type ~= "DROPDOWN") then
                if (tColumn.Type == "TOGGLE" or tColumn.Type == "CHECKLIST") then
                    if (sValue ~= "") then fCommitControl(nSource, sHeader, sValue == tColumn.On and tColumn.Off or tColumn.On); end
                else fEditControl(nSource, sHeader); end
            end
        end
        -- Consume this click: native handling would reopen the newly current cell's editor.
    end));
    oGrid:Connect(wx.wxEVT_GRID_CELL_RIGHT_CLICK, protect(function(oEvent)
        if (bFinal or bRefreshing or bScrollbarDrag) then return; end
        local nSource, sHeader = tSession.visible[oEvent:GetRow() + 1], tSession.headers[oEvent:GetCol() + 1];
        local tColumn = tColumns[sHeader];
        if (not nSource or not tColumn or (tColumn.Type ~= "TOGGLE" and tColumn.Type ~= "CHECKLIST")) then return; end
        tSession.select(nSource, oEvent:GetCol() + 1);
        local sValue = tSession.base[nSource][sHeader];
        if (sValue == "" or CSV.checkCell(tColumn, sValue)) then fCommitControl(nSource, sHeader, sValue == "" and tColumn.Off or ""); end
    end));
    oGrid:Connect(wx.wxEVT_GRID_SELECT_CELL, protect(function(oEvent)
        if (bScrollbarDrag) then oEvent:Veto(); return; end
        if (not bRefreshing) then
            local nSource = tSession.visible[oEvent:GetRow() + 1];
            if (nSource) then tSession.select(nSource, oEvent:GetCol() + 1); end
        end
        oEvent:Skip();
    end));
    oGrid:Connect(wx.wxEVT_GRID_CELL_CHANGED, protect(function(oEvent)
        if (bRefreshing or bFinal) then return; end
        local nSource = tSession.visible[oEvent:GetRow() + 1];
        local sHeader = tSession.headers[oEvent:GetCol() + 1];
        local sValue = oGrid:GetCellValue(oEvent:GetRow(), oEvent:GetCol());
        local bOK, sError = pcall(tSession.edit, nSource, sHeader, sValue);
        if (not bOK) then
            tCellValues, tLastVisible = {}, nil;
            refresh();
            error(sError, 0);
        end
    end));

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.editCode
    @desc Opens the selected base code cell in the modal code editor and applies accepted changes through the session.
    @vis private
    !]]
    local function editCode()
        local nSource = tSession.selected;
        local sHeader = tSession.headers[tSession.column];
        assert(not bFinal and nSource and tSession.codeColumns[sHeader] ~= nil, "Select a base code cell.");
        -- Commit this cell through the existing processor while retaining the modal editing guard.
        local function fSave(sEncoded)
            tSession.editing = false;
            local bOK, sError = pcall(tSession.edit, nSource, sHeader, sEncoded);
            tSession.editing = true;
            assert(bOK, sError);
        end
        tSession.editing = true;
        local bOK, sResult = pcall(dCodeEditor.edit, dFrame,
            tSession.base[nSource][sHeader], "Code Editor - Row "..nSource.." - "..tSession.base[nSource].Name.." - "..sHeader, fSave);
        tSession.editing = false;
        assert(bOK, sResult);
    end

    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.placeTextEditor
    @desc Fits the native text editor inside the visible cell before mapping an optional double-click to the caret.
    @vis private
    !]]
    local function placeTextEditor()
        local tClick = tDoubleClickText;
        tDoubleClickText = nil;
        if (bClosed or not oGrid:IsCellEditControlEnabled()) then return; end
        local nRow, nColumn = oGrid:GetGridCursorRow(), oGrid:GetGridCursorCol();
        if (nRow < 0 or nColumn < 0 or nRow >= oGrid:GetNumberRows() or nColumn >= oGrid:GetNumberCols()) then return; end
        -- Native BeginEdit focuses its control; do not acquire a GC-managed editor reference.
        local oControl = wx.wxWindow.FindFocus();
        if (not oControl or oControl:GetParent() ~= oGrid:GetGridWindow() or
            not oControl:IsKindOf(wx.wxClassInfo.FindClass("wxTextCtrl"))) then return; end
        local oText = oControl:DynamicCast("wxTextCtrl");
        -- wxGrid can shift a wide editor left across unrelated cells to fit its right edge.
        local oRect = oGrid:CellToRect(nRow, nColumn);
        local nX = oGrid:CalcScrolledPosition(oRect:GetX(), oRect:GetY());
        local nLeft = math.max(0, nX + 1);
        local nRight = math.min(oGridWindow:GetClientSize():GetWidth(), nX + oRect:GetWidth() - 1);
        if (nRight <= nLeft) then return; end
        local nEditorX, nEditorY = oText:GetPositionXY();
        local nWidth, nHeight = oText:GetSizeWH();
        if (nEditorX ~= nLeft or nWidth ~= nRight - nLeft) then
            oText:SetSize(nLeft, nEditorY, nRight - nLeft, nHeight);
        end
        if (not tClick or nRow ~= tClick.row or nColumn ~= tClick.column) then return; end
        -- BeginEdit may have scrolled to the end of a long value before the hit test.
        oText:SetInsertionPoint(0);
        local nResult, nPosition = oText:HitTestPos(oText:ScreenToClient(tClick.screen));
        if (nResult ~= wx.wxTE_HT_UNKNOWN and nPosition and nPosition >= 0) then
            oText:SetSelection(nPosition, nPosition);
        end
    end
    dFrame:Connect(oTextEditTimer:GetId(), wx.wxEVT_TIMER, protect(placeTextEditor));
    oGrid:Connect(wx.wxEVT_GRID_EDITOR_SHOWN, function(oEvent)
        oTextEditTimer:Start(1, true);
        oEvent:Skip();
    end);
    oGrid:Connect(wx.wxEVT_GRID_EDITOR_HIDDEN, function(oEvent)
        tDoubleClickText = nil;
        oTextEditTimer:Stop();
        oEvent:Skip();
    end);

    oEditCode:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(editCode));
    oGrid:Connect(wx.wxEVT_GRID_CELL_LEFT_DCLICK, protect(function(oEvent)
        if (bScrollbarDrag) then return; end
        tDoubleClickText = nil;
        local sHeader = tSession.headers[oEvent:GetCol() + 1];
        if (not bFinal and tSession.codeColumns[sHeader] ~= nil) then
            tSession.select(tSession.visible[oEvent:GetRow() + 1], oEvent:GetCol() + 1);
            editCode();
        else
            if (not bFinal and not oGrid:IsReadOnly(oEvent:GetRow(), oEvent:GetCol()) and
                INIFile.GetValue(FS.AppCFG, "Grids", "DoubleClickTextEditing") == "caret") then
                tDoubleClickText = {row = oEvent:GetRow(), column = oEvent:GetCol(), screen = oGrid:ClientToScreen(oEvent:GetPosition())};
            end
            oEvent:Skip();
        end
    end));
    oReprocess:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
        tSession.options.onReprocess(tSession.selected);
    end));
    local function fSaveData()
        if (bFinal or tSession.editing or tSession.exporting) then return; end
        if (oGrid:IsCellEditControlEnabled()) then
            oGrid:SaveEditControlValue();
            oGrid:DisableCellEditControl();
        end
        if (tSession.dirty and type(tSession.options.onSave) == "function") then tSession.save(); end
    end
    oInfo:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
        if (tSession.editing or tSession.exporting) then return; end
        if (oGrid:IsCellEditControlEnabled()) then oGrid:SaveEditControlValue(); oGrid:DisableCellEditControl(); end
        require("Windows.CardSetInfo").show(dFrame, tSession, bFinal);
    end));
    oSave:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(fSaveData));
    if (oOrder) then
        oOrder:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
            if (oGrid:IsCellEditControlEnabled()) then oGrid:SaveEditControlValue(); oGrid:DisableCellEditControl(); end
            DataGrid.showOrder(dFrame, tSession);
        end));
    end
    if (not bFinal) then
        dFrame:Connect(wx.wxEVT_CHAR_HOOK, protect(function(oEvent)
            -- Keep text-editing shortcuts in the focused cell, ahead of grid navigation.
            if (oGrid:IsCellEditControlEnabled() and oEvent:ControlDown() and
                not oEvent:AltDown() and not oEvent:ShiftDown()) then
                local nKey = oEvent:GetKeyCode();
                local oControl = wx.wxWindow.FindFocus();
                if ((nKey == 65 or nKey == 90) and oControl and
                    oControl:GetParent() == oGrid:GetGridWindow() and
                    oControl:IsKindOf(wx.wxClassInfo.FindClass("wxTextCtrl"))) then
                    local oText = oControl:DynamicCast("wxTextCtrl");
                    if (nKey == 65) then oText:SelectAll();
                    elseif (oText:CanUndo()) then oText:Undo(); end
                    return;
                end
            end
            if (CFS.Keybinds.Matches("Data Grid", "Save", oEvent)) then fSaveData();
            else oEvent:Skip(); end
        end));
    end
    dFrame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
        tDoubleClickText = nil; oTextEditTimer:Stop();
        if (oEvent:CanVeto()) then dFrame:Hide(); oEvent:Veto();
        else bClosed = true; oScrollTimer:Stop(); oWindowState.close(); oEvent:Skip(); end
    end);
    oScrollTimer = wx.wxTimer(dFrame, wx.wxNewId());
    local nLastX, nLastY = oGrid:GetViewStart();
    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.syncScroll
    @desc Updates native grid scroll position from the shared session.
    @param any nX X.
    @param any nY Y.
    @vis private
    !]]
    local function syncScroll(nX, nY)
        if (bClosed or (nX == nLastX and nY == nLastY)) then return; end
        fClearToolTip();
        oGrid:Scroll(nX, nY);
        nLastX, nLastY = oGrid:GetViewStart();
        fPlaceControls();
    end
    local tWheelRemainders = {};
    --[[!
    @fqxn CFS.Windows.DataGrid.Private.Functions.scrollWheel
    @desc Consumes wheel events as viewport movement only, without moving the cell cursor
    or changing selection. Native grid cell/label windows forward wheel events to the grid.
    Keep separate fractional deltas for each axis and honor system line/page scrolling.
    The existing scroll timer publishes the resulting viewport to the paired data grid.
    @param wxMouseEvent oEvent Wheel event forwarded to the shared grid control.
    @vis private
    !]]
    local function scrollWheel(oEvent)
        if (bClosed or bRefreshing) then return; end
        local nAxis			= oEvent:GetWheelAxis();
        local bHorizontal	= nAxis == wx.wxMOUSE_WHEEL_HORIZONTAL;
        if (not bHorizontal and nAxis ~= wx.wxMOUSE_WHEEL_VERTICAL) then return; end
        local nDelta = oEvent:GetWheelDelta();
        if (nDelta <= 0) then return; end

        local nRemainder	= (tWheelRemainders[nAxis] or 0) + oEvent:GetWheelRotation();
        local nNotches	= nRemainder / nDelta;
        local nSteps		= nNotches > 0 and math.floor(nNotches) or math.ceil(nNotches);
        tWheelRemainders[nAxis] = nRemainder - nSteps * nDelta;
        if (nSteps == 0) then return; end

        local nUnits = oEvent:GetLinesPerAction();
        if (oEvent:IsPageScroll()) then
            local nOrientation = bHorizontal and wx.wxHORIZONTAL or wx.wxVERTICAL;
            nUnits = oGrid:GetScrollThumb(nOrientation);
            -- Native page-wheel handling scrolls one page per completed wheel event.
            nSteps = nSteps > 0 and 1 or -1;
        end
        if (nUnits <= 0) then return; end

        local nX, nY = oGrid:GetViewStart();
        if (bHorizontal) then oGrid:Scroll(math.max(0, nX + nSteps * nUnits), nY);
        else oGrid:Scroll(nX, math.max(0, nY - nSteps * nUnits)); end
        -- Do not Skip: the native wheel path must not process this event again.
    end
    oGrid:Connect(wx.wxEVT_MOUSEWHEEL, protect(scrollWheel));

    tSession.subscribeScroll(syncScroll);
    dFrame:Connect(oScrollTimer:GetId(), wx.wxEVT_TIMER, function()
        if (bClosed or bRefreshing or not dFrame:IsShown()) then return; end
        if (not wx.wxGetMouseState():LeftIsDown()) then
            bGridMouseDown = false;
            fScrollbarDrag(false);
        end
        local nX, nY = oGrid:GetViewStart();
        if (nX ~= nLastX or nY ~= nLastY) then
            fClearToolTip();
            nLastX, nLastY = nX, nY;
            tSession.scroll(nX, nY);
            fPlaceControls();
        end
    end);
    oScrollTimer:Start(30);
    oGridWindow:Connect(wx.wxEVT_SIZE, function(oEvent) fPlaceControls(); oEvent:Skip(); end);
    oGrid:Connect(wx.wxEVT_GRID_COL_SIZE, function(oEvent) fPlaceControls(); oEvent:Skip(); end);
    if (tSession.options.subscribeExportStatus) then
        unregisterExportStatus = tSession.options.subscribeExportStatus(function(sText)
            if (bClosed) then return; end
            sExportStatus = sText;
            dFrame:SetStatusText(sText);
            dFrame:GetStatusBar():Update();
        end);
        dFrame:Connect(wx.wxEVT_DESTROY, function(oEvent)
            if (oEvent:GetId() == dFrame:GetId() and unregisterExportStatus) then unregisterExportStatus(); end
            oEvent:Skip();
        end);
    end
    tSession.subscribe(refresh);
    GridStyle.subscribe(refresh);
    refresh();

    return {frame = dFrame, grid = oGrid, search = oSearch, info = oInfo, stackButtons = tStackButtons,
        filterColumn = oFilterColumn, filterText = oFilterText, sort = oSort,
        exportType = oExportType, exportOptions = oExportOptions, exportButtons = tExportButtons, exportRows = exportRows, descending = oDescending, editCode = editCode, sortHeader = sortHeader,
        --[[!
        @fqxn CFS.Windows.DataGrid.Private.Functions.show
        @desc Shows and raises the data window.
        @vis private
        !]]
        show = function() dFrame:Show(true); dFrame:Layout(); dPanel:Layout(); fPlaceControls(); dFrame:Raise(); end,
        --[[!
        @fqxn CFS.Windows.DataGrid.Private.Functions.close
        @desc Closes the data window through its native close handling.
        @vis private
        !]]
        close = function() if (unregisterExportStatus) then unregisterExportStatus(); end oTextEditTimer:Stop(); oScrollTimer:Stop(); oWindowState.close(); bClosed = true; dFrame:Destroy(); end};
end

return DataGrid;


