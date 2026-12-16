--[[!
@fqxn CFS.Windows.Architect
@desc Card Forge Architect edits the active game's table through an object tree, numeric properties and an interactive canvas.
!]]
local wx = require("wx");
local DieMaterial = require("Architect.DieMaterial");
local Preview = require("Windows.Architect.DeckPreview");
local DeckBuilder = require("Windows.Architect.DeckBuilder");
local Layout = require("Architect.Layout");
local Canvas = require("Windows.Architect.Canvas");
local WindowState = require("Windows.WindowState");
local Architect = {};
WindowState.register("Architect", {savePosition = true, saveSize = true, saveVisible = false});

--[[!
@fqxn CFS.Windows.Architect.create
@desc Opens the layout belonging to one game. Unsaved changes are checked before closing.
@param any dParent Main Studio frame.
@param string sGame Game display name.
@param string pInfo Game settings path captured at open time.
@param function fClosed Releases the owning window reference.
@ret table tWindow Window controls and lifecycle operations.
!]]
function Architect.create(dParent, sGame, pInfo, fClosed)
    local tLayout = Layout.open(pInfo);
    local oRoot = tLayout.root;
    local oSelected = oRoot;
    local sTitle = "Card Forge Architect - "..sGame;
    local dFrame = wx.wxFrame(dParent, wx.wxID_ANY, sTitle, wx.wxDefaultPosition, wx.wxSize(1150, 780));
    dFrame:SetMinSize(wx.wxSize(810, 630));
    local oState = WindowState.bind(dFrame, "Architect");
    local oMenuBar, oFile, oView = wx.wxMenuBar(), wx.wxMenu(), wx.wxMenu();
    local nGrid, nSnap = wx.wxNewId(), wx.wxNewId();
    local tGrid = tLayout.grid;
    local oSaveItem = oFile:Append(wx.wxID_SAVE, "&Save Layout\tCtrl+S");
    oFile:AppendSeparator();
    oFile:Append(wx.wxID_CLOSE, "&Close\tCtrl+W");
    local oGridItem = oView:AppendCheckItem(nGrid, "Show &Grid\tCtrl+G");
    local oSnapItem = oView:AppendCheckItem(nSnap, "&Snap to Grid\tCtrl+Shift+G");
    local nRoll = wx.wxNewId();
    local oRoll = oView:AppendCheckItem(nRoll, "&Roll Dice");
    oView:AppendSeparator();
    oView:Append(wx.wxID_ZOOM_IN, "Zoom &In\tCtrl+=");
    oView:Append(wx.wxID_ZOOM_OUT, "Zoom &Out\tCtrl+-");
    oView:Append(wx.wxID_ZOOM_FIT, "&Fit Table\tCtrl+0");
    oMenuBar:Append(oFile, "&File");
    oMenuBar:Append(oView, "&View");
    local oDeckMenu = wx.wxMenu();
    local nNew, nEdit = wx.wxNewId(), wx.wxNewId();
    local oNewItem = oDeckMenu:Append(nNew, "&New Deck, Booster or Sideboard...");
    local oEditItem = oDeckMenu:Append(nEdit, "&Edit Recipe...");
    oMenuBar:Append(oDeckMenu, "&Decks");
    dFrame:SetMenuBar(oMenuBar);
    dFrame:CreateStatusBar();

    local dPanel = wx.wxPanel(dFrame, wx.wxID_ANY);
    local oBody, oTools = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxHORIZONTAL);
    local pIcons = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."../../Images/Controls/";
    local tButtons = {};

    --[[!
    @fqxn CFS.Windows.Architect.tool
    @desc Loads the PNG companion of a toolbar SVG and assigns its tooltip.
    !]]
    local function tool(sName, sHint, bToggle)
        local oBitmap = wx.wxBitmap(pIcons..sName..".png", wx.wxBITMAP_TYPE_PNG);
        local oButton = (bToggle and wx.wxBitmapToggleButton or wx.wxBitmapButton)(dPanel,
            wx.wxID_ANY, oBitmap, wx.wxDefaultPosition, wx.wxSize(30, 30));
        oButton:SetToolTip(sHint);
        oTools:Add(oButton, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 1);
        return oButton;
    end

    --[[!
    @fqxn CFS.Windows.Architect.divider
    @desc Separates editing controls, card objects, dice and tokens.
    !]]
    local function divider()
        oTools:Add(wx.wxStaticLine(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(2, 24),
            wx.wxLI_VERTICAL), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT + wx.wxRIGHT, 4);
    end

    local oSave = tool("Save", "Save layout for "..sGame.." (Ctrl+S)");
    local oOptions = tool("Options", "Architect options");
    local oGrid = tool("Architect/Grid", "Show or hide the design grid (Ctrl+G)", true);
    local oSnap = tool("Architect/Snap", "Snap moves and resized edges to the grid (Ctrl+Shift+G)", true);
    oGrid:SetValue(tGrid.visible);
    oGridItem:Check(tGrid.visible);
    oSnap:SetValue(tGrid.snap);
    oSnapItem:Check(tGrid.snap);
    divider();
    tButtons.Zone = tool("Architect/Zone", "Add a zone inside the selected zone");
    tButtons.Deck = tool("Architect/Deck", "Add a deck inside the selected zone");
    tool("Architect/DeckGroup", "Deck group"):Enable(false);
    tool("Architect/Card", "Card"):Enable(false);
    divider();
    for _, nSides in ipairs({4, 6, 8, 10, 12, 16, 20, 24, 100}) do
        tButtons["D"..nSides] = tool("Architect/D"..nSides, "Add a "..nSides.."-sided die. Use View > Roll Dice to throw it.");
    end
    tool("Architect/Coin", "Flip a coin"):Enable(false);
    divider();
    for _, sShape in ipairs({"Round", "Square", "Diamond", "Hex", "Triangle"}) do
        tool("Architect/"..sShape.."Token", sShape.." token"):Enable(false);
    end
    tool("Architect/Counter", "Number counter"):Enable(false);
    oBody:Add(oTools, 0, wx.wxEXPAND + wx.wxTOP + wx.wxBOTTOM, 4);

    local dSettings = wx.wxDialog(dFrame, wx.wxID_ANY, "Architect Options", wx.wxDefaultPosition,
        wx.wxDefaultSize, wx.wxDEFAULT_DIALOG_STYLE);
    local oSettings = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oSpacing = wx.wxSpinCtrl(dSettings, wx.wxID_ANY, "", wx.wxDefaultPosition,
        wx.wxSize(60, -1), wx.wxSP_ARROW_KEYS, 1, math.max(999, tGrid.spacing), tGrid.spacing);
    oSpacing:SetToolTip("Distance between grid points in table units");
    oSettings:Add(wx.wxStaticText(dSettings, wx.wxID_ANY, "Grid spacing"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 8);
    oSettings:Add(oSpacing, 0, wx.wxALL, 5);
    oSettings:Add(wx.wxStaticText(dSettings, wx.wxID_ANY, "table units"), 0, wx.wxALIGN_CENTER_VERTICAL);
    local oContent = wx.wxBoxSizer(wx.wxVERTICAL);
    oContent:Add(oSettings, 0, wx.wxALL, 14);
    local oRate = wx.wxSpinCtrl(dSettings, wx.wxID_ANY, "", wx.wxDefaultPosition,
        wx.wxSize(60, -1), wx.wxSP_ARROW_KEYS, 1, 100, tGrid.zoomRate);
    oRate:SetToolTip("Percentage change per zoom step. Ctrl + wheel zooms around the pointer.");
    local oZoomRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    oZoomRow:Add(wx.wxStaticText(dSettings, wx.wxID_ANY, "Zoom rate"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 8);
    oZoomRow:Add(oRate, 0, wx.wxALL, 5);
    oZoomRow:Add(wx.wxStaticText(dSettings, wx.wxID_ANY, "% per step"), 0, wx.wxALIGN_CENTER_VERTICAL);
    oContent:Add(oZoomRow, 0, wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 14);
    local oClose = wx.wxButton(dSettings, wx.wxID_CLOSE, "Close");
    oContent:Add(oClose, 0, wx.wxALIGN_RIGHT + wx.wxRIGHT + wx.wxBOTTOM, 14);
    dSettings:SetSizerAndFit(oContent);

    --[[!
    @fqxn CFS.Windows.Architect.showOptions
    @desc Opens the game settings as a modal dialog centered on Architect.
    !]]
    local function showOptions()
        dSettings:CentreOnParent();
        oSpacing:SetFocus();
        dSettings:ShowModal();
    end

    --[[!
    @fqxn CFS.Windows.Architect.hideOptions
    @desc Keeps live grid changes in the layout until the user saves or discards it.
    !]]
    local function hideOptions()
        if (dSettings:IsModal()) then dSettings:EndModal(wx.wxID_CLOSE); end
    end
    oOptions:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, showOptions);
    oClose:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, hideOptions);
    dSettings:Connect(wx.wxEVT_CLOSE_WINDOW, hideOptions);

    local oOuter = wx.wxSplitterWindow(dPanel, wx.wxID_ANY);
    local oSplit = wx.wxSplitterWindow(oOuter, wx.wxID_ANY);
    local oTabs = wx.wxNotebook(oOuter, wx.wxID_ANY);
    local dDecks = wx.wxPanel(oTabs, wx.wxID_ANY);
    local oSide = wx.wxBoxSizer(wx.wxVERTICAL);
    local oList = wx.wxListBox(dDecks, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {}, wx.wxLB_HSCROLL);
    oList:SetToolTip("Double-click to edit a recipe. Select a deck placement and use Assign to link it.");
    local oSideRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oCreate = wx.wxButton(dDecks, wx.wxID_ANY, "New...");
    local oAssign = wx.wxButton(dDecks, wx.wxID_ANY, "Assign");
    oSideRow:Add(oCreate, 1, wx.wxRIGHT, 4);
    oSideRow:Add(oAssign, 1);
    oSide:Add(oList, 1, wx.wxEXPAND + wx.wxALL, 5);
    oSide:Add(oSideRow, 0, wx.wxEXPAND + wx.wxALL, 5);
    dDecks:SetSizer(oSide);
    oTabs:AddPage(dDecks, "Decks", true);
    oTabs:AddPage(wx.wxPanel(oTabs, wx.wxID_ANY), "Phases", false);
    local oLeft = wx.wxSplitterWindow(oSplit, wx.wxID_ANY);
    local dObjects = wx.wxPanel(oLeft, wx.wxID_ANY);
    local dProperties = wx.wxScrolledWindow(oLeft, wx.wxID_ANY);
    dProperties:SetScrollRate(0, 8);
    local oObjects, oProperties = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxVERTICAL);
    local oTree = wx.wxTreeCtrl(dObjects, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxTR_HAS_BUTTONS + wx.wxTR_LINES_AT_ROOT + wx.wxTR_SINGLE);
    oObjects:Add(wx.wxStaticText(dObjects, wx.wxID_ANY, "Objects"), 0, wx.wxALL, 9);
    oObjects:Add(oTree, 1, wx.wxEXPAND);
    dObjects:SetSizer(oObjects);
    local oNameRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oName = wx.wxTextCtrl(dProperties, wx.wxID_ANY, "");
    oNameRow:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, "Name"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oNameRow:Add(oName, 1, wx.wxEXPAND);
    oTree:SetToolTip("Double-click to rename. Drag a placement onto a zone to move it.");
    local oDescription = wx.wxStaticText(dProperties, wx.wxID_ANY, "");
    oProperties:Add(oNameRow, 0, wx.wxEXPAND + wx.wxALL, 5);
    oProperties:Add(oDescription, 0, wx.wxLEFT + wx.wxBOTTOM, 5);
    local tFields, tItems, tZones = {}, {}, {};
    local bLoading, bClosed = false, false;
    local tCanvas;
    for nIndex, sName in ipairs({"X", "Y", "Width", "Height"}) do
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oField = wx.wxSpinCtrl(dProperties, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(110, -1), wx.wxSP_ARROW_KEYS, 0, 1000000, 0);
        tFields[nIndex] = oField;
        oRow:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, sName), 1, wx.wxALIGN_CENTER_VERTICAL);
        oRow:Add(oField, 0, wx.wxALIGN_CENTER_VERTICAL);
        oProperties:Add(oRow, 0, wx.wxEXPAND + wx.wxALL, 4);
    end
    local oFinish = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oMaterial = wx.wxChoice(dProperties, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(110, -1), DieMaterial.names);
    oMaterial:SetToolTip("Die finish. Body and marking colors are preserved.");
    oFinish:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, "Material"), 1, wx.wxALIGN_CENTER_VERTICAL);
    oFinish:Add(oMaterial, 0, wx.wxALIGN_CENTER_VERTICAL);
    oProperties:Add(oFinish, 0, wx.wxEXPAND + wx.wxALL, 4);
    local oColors = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local tColors = {};
    for i, sLabel in ipairs({"Body", "Marks"}) do
        local oPicker = wx.wxColourPickerCtrl(dProperties, wx.wxID_ANY, wx.wxColour("#FFFFFF"));
        oPicker:SetMinSize(wx.wxSize(48, -1));
        oPicker:SetToolTip(i == 1 and "Die body color" or "Number and pip color");
        oColors:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, sLabel), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 6);
        oColors:Add(oPicker, 1, wx.wxALL, 4);
        tColors[i] = oPicker;
    end
    oProperties:Add(oColors, 0, wx.wxEXPAND);
    local oNumberRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oNumber = wx.wxSpinCtrl(dProperties, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxSize(55,-1), wx.wxSP_ARROW_KEYS, 1, 100, 1);
    local oInk = wx.wxColourPickerCtrl(dProperties, wx.wxID_ANY, wx.wxColour("#FFFFFF"));
    local oDefault = wx.wxButton(dProperties, wx.wxID_ANY, "Use Default", wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxBU_EXACTFIT);
    oNumber:SetToolTip("Choose the number or pip pattern to recolor");
    oInk:SetMinSize(wx.wxSize(38,-1));
    oInk:SetToolTip("Override Marks for this number only");
    oDefault:SetToolTip("Use the current Marks color for this number");
    oNumberRow:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, "No."), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 6);
    oNumberRow:Add(oNumber, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 4);
    oNumberRow:Add(oInk, 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
    oNumberRow:Add(oDefault, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 4);
    oProperties:Add(oNumberRow, 0, wx.wxEXPAND);
    local oRecipe = wx.wxBoxSizer(wx.wxVERTICAL);
    local oChoice = wx.wxChoice(dProperties, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(180,-1), {});
    local oActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oNew = wx.wxButton(dProperties, wx.wxID_ANY, "New...");
    local oEdit = wx.wxButton(dProperties, wx.wxID_ANY, "Edit...");
    oEdit:SetToolTip("Changes apply to every placement using this recipe");
    oActions:Add(oNew, 1, wx.wxRIGHT, 4);
    oActions:Add(oEdit, 1, wx.wxLEFT, 4);
    oRecipe:Add(oChoice, 0, wx.wxEXPAND + wx.wxBOTTOM, 6);
    local oPair = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oRole = wx.wxChoice(dProperties,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(92,-1),{"Draw","Discard"});
    local oFace = wx.wxChoice(dProperties,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(100,-1),{"Face Down","Face Up"});
    oPair:Add(oRole,1,wx.wxRIGHT,4);
    oPair:Add(oFace,1);
    oRecipe:Add(oPair,0,wx.wxEXPAND + wx.wxBOTTOM,6);
    local tSources = {};
    local oSourceTitle = wx.wxStaticText(dProperties,wx.wxID_ANY,"Accept discards from");
    local oSources = wx.wxCheckListBox(dProperties,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(175,76),{});
    local oSourceHint = wx.wxStaticText(dProperties,wx.wxID_ANY,"");
    oSources:SetToolTip("Check allowed sources. Leave all unchecked to allow any source.");
    oRecipe:Add(oSourceTitle,0,wx.wxBOTTOM,3);
    oRecipe:Add(oSources,0,wx.wxEXPAND);
    oRecipe:Add(oSourceHint,0,wx.wxTOP+wx.wxBOTTOM,3);
    oRecipe:Add(oActions, 0, wx.wxEXPAND);
    oProperties:Add(oRecipe, 0, wx.wxALL + wx.wxEXPAND, 5);
    dProperties:SetSizer(oProperties);
    oLeft:SetMinimumPaneSize(258);
    oLeft:SplitHorizontally(dObjects, dProperties, 305);

    --[[!
    @fqxn CFS.Windows.Architect.addZone
    @desc Maps each tree item to its own CoG object independent of label spelling.
    !]]
    local function addZone(oZone, oParent)
        local oItem = oParent and oTree:AppendItem(oParent, oZone.getName()) or oTree:AddRoot(oZone.getName());
        tItems[oZone] = oItem;
        tZones[oItem:GetValue()] = oZone;
        for _, oChild in ipairs(oZone.getChildZones()) do
            addZone(oChild, oItem);
        end
    end
    addZone(oRoot);
    oTree:ExpandAll();

    --[[!
    @fqxn CFS.Windows.Architect.update
    @desc Shows dirty state and refreshes the selected rectangle without disturbing text entry.
    !]]
    local function update()
        local bDirty = tLayout.changed();
        oSave:Enable(bDirty);
        oSaveItem:Enable(bDirty);
        dFrame:SetTitle((bDirty and "* " or "")..sTitle);
        local sBounds = string.format("X %d     Y %d     Width %d     Height %d", table.unpack(oSelected.getBounds()));
        dFrame:SetStatusText(oSelected.getName().."     |     "..sBounds..(bDirty and "     |     Unsaved changes" or ""));
        tCanvas.refresh(oSelected, tGrid.visible, tGrid.snap, tGrid.spacing);
    end

    --[[!
    @fqxn CFS.Windows.Architect.properties
    @desc Keeps child rectangles inside the table and prevents resizing the table past its children.
    !]]
    local function properties(nEditing)
        bLoading = true;
        local t = oSelected.getBounds();
        local tRoot = (oSelected == oRoot and oRoot or oSelected.getParentZone()).getBounds();
        local tMin, tMax = {0, 0, 1, 1}, {1000000, 1000000, 1000000, 1000000};
        for _, oChild in ipairs(oSelected.getChildZones()) do
            local r = oChild.getBounds();
            tMin[3] = math.max(tMin[3], r[1] + r[3]);
            tMin[4] = math.max(tMin[4], r[2] + r[4]);
        end
        if (oSelected ~= oRoot) then
            tMax = {tRoot[3] - t[3], tRoot[4] - t[4], tRoot[3] - t[1], tRoot[4] - t[2]};
        end
        for nIndex, oField in ipairs(tFields) do
            if (nIndex ~= nEditing) then
                oField:Enable(nIndex < 3 or not (tLayout.display[oSelected] or tLayout.dice[oSelected]));
                oField:SetRange(tMin[nIndex], tMax[nIndex]);
                oField:SetValue(t[nIndex]);
            end
        end
        bLoading = false;
        update();
    end

    --[[!
    @fqxn CFS.Windows.Architect.showNumberColor
    @desc Displays the selected number's effective ink without assigning an override.
    !]]
    local function showNumberColor()
        local oDie = tLayout.dice[oSelected];
        if (not oDie) then return; end
        local sColor = oDie.getMarkOverrides()[oNumber:GetValue()];
        local _, sDefault = oDie.getColors();
        oInk:SetColour(wx.wxColour(sColor or sDefault));
        oDefault:Enable(sColor ~= nil);
    end

    --[[!
    @fqxn CFS.Windows.Architect.sourceState
    @desc Only discard placements restrict sources. Keep checked objects when switching roles.
    !]]
    local function sourceState(v)
        oSources:Enable(v.discard);
        oSourceTitle:Enable(v.discard);
        oSourceHint:SetLabel(not v.discard and "Available for discard piles" or
            next(v.sources) and "Only checked sources" or "None checked = any source");
        oSourceHint:Enable(v.discard);
    end

    --[[!
    @fqxn CFS.Windows.Architect.checkSources
    @desc Uses placement identity rather than editable names for the checked list.
    !]]
    local function checkSources()
        local v = tLayout.display[oSelected];
        if (bLoading or not v or not v.discard) then return; end
        for i, o in ipairs(tSources) do
            v.sources[o] = oSources:IsChecked(i-1) and true or nil;
        end
        sourceState(v);
        update();
    end
    oSources:Connect(wx.wxEVT_COMMAND_CHECKLISTBOX_TOGGLED,checkSources);

    --[[!
    @fqxn CFS.Windows.Architect.selectZone
    @desc Synchronizes the tree selection, description and rectangle controls.
    !]]
    local function selectZone(oZone)
        if (not oZone or bLoading) then return; end
        oSelected = oZone;
        local bCanAdd = not oRoll:IsChecked() and not tLayout.dice[oZone] and tLayout.kinds[oZone] ~= "Deck";
        for _, oButton in pairs(tButtons) do oButton:Enable(bCanAdd); end
        bLoading = true;
        oTree:SelectItem(tItems[oZone]);
        oName:ChangeValue(oZone.getName());
        local bDeck = tLayout.kinds[oZone] == "Deck";
        oRecipe:ShowItems(bDeck);
        oTabs:Enable(not oRoll:IsChecked());
        oAssign:Enable(bDeck and oList:GetSelection() >= 0);
        if (bDeck) then
            local v = tLayout.display[oZone];
            tSources = tLayout.sources(oZone);
            oSources:Clear();
            for i, o in ipairs(tSources) do
                oSources:Append(o.getName());
                oSources:Check(i-1,v.sources[o] == true);
            end
            sourceState(v);
            oRole:SetSelection(v.discard and 1 or 0);
            oFace:SetSelection(v.up and 1 or 0);
        end
        oNewItem:Enable(not oRoll:IsChecked());
        oEditItem:Enable(not oRoll:IsChecked() and #tLayout.decks > 0);
        if (bDeck) then
            oChoice:Clear();
            oChoice:Append("Unassigned");
            for _, t in ipairs(tLayout.decks) do oChoice:Append(t.name.." ("..t.kind..")"); end
            oChoice:SetSelection(tLayout.links[oZone] or 0);
            oEdit:Enable(tLayout.links[oZone] ~= nil);
        end
        oDescription:SetLabel(oZone.getDescription());
        local oDie = tLayout.dice[oZone];
        oFinish:ShowItems(not not oDie);
        oColors:ShowItems(not not oDie);
        oNumberRow:ShowItems(not not oDie);
        if (oDie) then
            oNumber:SetRange(1, oDie.getSides());
            oNumber:SetValue(oDie.getFace());
            showNumberColor();
            oMaterial:SetStringSelection(oDie.getMaterial());
            local sBody, sMark = oDie.getColors();
            tColors[1]:SetColour(wx.wxColour(sBody));
            tColors[2]:SetColour(wx.wxColour(sMark));
        end
        dProperties:Layout();
        dProperties:FitInside();
        bLoading = false;
        properties();
    end

    --[[!
    @fqxn CFS.Windows.Architect.editDieColors
    @desc Applies the selected die's body and pip or number colors to its preview.
    !]]
    local function editDieColors()
        local oDie = tLayout.dice[oSelected];
        if (bLoading or not oDie) then return; end
        oDie.setColors(tColors[1]:GetColour():GetAsString(wx.wxC2S_HTML_SYNTAX),
            tColors[2]:GetColour():GetAsString(wx.wxC2S_HTML_SYNTAX));
        showNumberColor();
        update();
    end
    --[[!
    @fqxn CFS.Windows.Architect.editNumberColor
    @desc Changes or clears the selected die number's override and refreshes the table.
    !]]
    local function editNumberColor(oEvent)
        local oDie = tLayout.dice[oSelected];
        if (bLoading or not oDie) then return; end
        local sColor;
        if (oEvent:GetId() == oInk:GetId()) then
            sColor = oInk:GetColour():GetAsString(wx.wxC2S_HTML_SYNTAX);
        end
        oDie.setMarkColor(oNumber:GetValue(), sColor);
        showNumberColor();
        update();
    end
    oNumber:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, showNumberColor);
    oNumber:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, showNumberColor);
    oInk:Connect(wx.wxEVT_COMMAND_COLOURPICKER_CHANGED, editNumberColor);
    oDefault:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, editNumberColor);
    for _, oPicker in ipairs(tColors) do
        oPicker:Connect(wx.wxEVT_COMMAND_COLOURPICKER_CHANGED, editDieColors);
    end

    --[[!
    @fqxn CFS.Windows.Architect.editDieMaterial
    @desc Refreshes the selected die immediately after a finish change.
    !]]
    local function editDieMaterial()
        local oDie = tLayout.dice[oSelected];
        if (bLoading or not oDie) then return; end
        oDie.setMaterial(oMaterial:GetStringSelection());
        update();
    end
    oMaterial:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, editDieMaterial);

    for sKind, oButton in pairs(tButtons) do
        --[[!
        @fqxn CFS.Windows.Architect.addObject
        @desc Adds the selected tool's object to the current zone and selects the new child.
        !]]
        local function addObject()
            local oParent = tItems[oSelected];
            local oZone, sReason = tLayout.add(oSelected, sKind);
            if (not oZone) then wx.wxMessageBox(sReason,"Cannot fit object",wx.wxOK,dFrame); return; end
            addZone(oZone, oParent);
            oTree:Expand(oParent);
            selectZone(oZone);
        end
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, addObject);
    end

    --[[!
    @fqxn CFS.Windows.Architect.rollStatus
    @desc Reports the active die and the settled face without modifying the layout.
    !]]
    local function rollStatus(sMessage)
        dFrame:SetStatusText(sMessage);
    end
    --[[!
    @fqxn CFS.Windows.Architect.rendered
    @desc Repaints the current view after an asynchronous preview finishes.
    !]]
    local function rendered()
        if (not bClosed) then tCanvas.panel:Refresh(); end
    end
    tLayout.preview = Preview.create(tLayout, rendered);
    tCanvas = Canvas.create(oSplit, oRoot, selectZone, properties, tLayout.kinds, tGrid, tLayout.dice, rollStatus, tLayout);

    --[[!
    @fqxn CFS.Windows.Architect.rollMode
    @desc Temporarily suspends placement edits while dice are being tested.
    !]]
    local function rollMode()
        local bRolling = oRoll:IsChecked();
        tCanvas.rollMode(bRolling);
        oTree:Enable(not bRolling);
        dProperties:Enable(not bRolling);
        selectZone(oSelected);
        if (bRolling) then rollStatus("Drag and release a die to roll. Uncheck View > Roll Dice to resume editing."); end
    end
    dFrame:Connect(nRoll, wx.wxEVT_COMMAND_MENU_SELECTED, rollMode);

    --[[!
    @fqxn CFS.Windows.Architect.zoom
    @desc Routes View commands to centered zoom or fit without changing zone coordinates.
    !]]
    local function zoom(oEvent)
        local nID = oEvent:GetId();
        tCanvas.zoom(nID == wx.wxID_ZOOM_IN and 1 or nID == wx.wxID_ZOOM_OUT and -1 or 0);
    end
    for _, nID in ipairs({wx.wxID_ZOOM_IN, wx.wxID_ZOOM_OUT, wx.wxID_ZOOM_FIT}) do
        dFrame:Connect(nID, wx.wxEVT_COMMAND_MENU_SELECTED, zoom);
    end
    oSplit:SetMinimumPaneSize(230);
    oSplit:SplitVertically(oLeft, tCanvas.panel, 275);
    oOuter:SetMinimumPaneSize(185);
    oOuter:SetSashGravity(1);
    oOuter:SplitVertically(oSplit, oTabs, -235);
    oBody:Add(oOuter, 1, wx.wxEXPAND);
    dPanel:SetSizer(oBody);

    --[[!
    @fqxn CFS.Windows.Architect.treeSelection
    @desc Resolves a user selection to its zone.
    !]]
    local function treeSelection(oEvent)
        if (not bLoading and oEvent:GetItem():IsOk()) then selectZone(tZones[oEvent:GetItem():GetValue()]); end
    end
    oTree:Connect(wx.wxEVT_COMMAND_TREE_SEL_CHANGED, treeSelection);

    --[[!
    @fqxn CFS.Windows.Architect.rename
    @desc Changes the selected placement label without renaming the assigned recipe.
    !]]
    local function rename()
        if (bLoading or bClosed) then return; end
        local s = oName:GetValue():match("^%s*(.-)%s*$");
        if (s ~= "" and s ~= oSelected.getName()) then
            oSelected.setName(s);
            oTree:SetItemText(tItems[oSelected], s);
            update();
        end
    end

    --[[!
    @fqxn CFS.Windows.Architect.finishName
    @desc Restores the last valid label after a blank edit.
    !]]
    local function finishName(oEvent)
        if (not bClosed) then oName:ChangeValue(oSelected.getName()); end
        oEvent:Skip();
    end

    --[[!
    @fqxn CFS.Windows.Architect.beginName
    @desc Activating an object selects its editable name in Properties.
    !]]
    local function beginName(oEvent)
        selectZone(tZones[oEvent:GetItem():GetValue()]);
        oName:SetFocus();
        oName:SelectAll();
    end
    oName:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, rename);
    oName:Connect(wx.wxEVT_KILL_FOCUS, finishName);
    oTree:Connect(wx.wxEVT_COMMAND_TREE_ITEM_ACTIVATED, beginName);

    local oMoving;
    --[[!
    @fqxn CFS.Windows.Architect.beginMove
    @desc Allows dragging user placements, leaving the table and its required zones anchored.
    !]]
    local function beginMove(oEvent)
        oMoving = tZones[oEvent:GetItem():GetValue()];
        if (tLayout.kinds[oMoving]) then oEvent:Allow(); else oMoving = nil; end
    end

    --[[!
    @fqxn CFS.Windows.Architect.endMove
    @desc Drops a subtree into a zone and synchronizes both views after a valid move.
    !]]
    local function endMove(oEvent)
        local oZone = oMoving;
        oMoving = nil;
        if (not oZone or not oEvent:GetItem():IsOk()) then return; end
        local oParent = tZones[oEvent:GetItem():GetValue()];
        local bOK, sError = pcall(tLayout.move, oZone, oParent);
        if (not bOK) then
            dFrame:SetStatusText(tostring(sError):gsub("^.-:%d+: ", "").."");
            return;
        end
        bLoading = true;
        oTree:DeleteAllItems();
        tItems, tZones = {}, {};
        addZone(oRoot);
        oTree:ExpandAll();
        bLoading = false;
        selectZone(oZone);
    end
    oTree:Connect(wx.wxEVT_COMMAND_TREE_BEGIN_DRAG, beginMove);
    oTree:Connect(wx.wxEVT_COMMAND_TREE_END_DRAG, endMove);

    --[[!
    @fqxn CFS.Windows.Architect.assign
    @desc Selects or clears a saved recipe on a deck placement.
    !]]
    local function assign()
        if (bLoading or tLayout.kinds[oSelected] ~= "Deck") then return; end
        local i = oChoice:GetSelection();
        local ok,s = tLayout.fit(oSelected,tLayout.decks[i]);
        if (not ok) then
            oChoice:SetSelection(tLayout.links[oSelected] or 0);
            wx.wxMessageBox(s,"Cannot fit deck",wx.wxOK,dFrame);
            return;
        end
        tLayout.links[oSelected] = i > 0 and i or nil;
        oEdit:Enable(i > 0);
        tLayout.preview.sync();
        properties();
    end

    --[[!
    @fqxn CFS.Windows.Architect.refreshList
    @desc Shows every recipe in the current game, including those with no placement.
    !]]
    local function refreshList(n)
        oList:Clear();
        for _, t in ipairs(tLayout.decks) do
            local count = 0;
            for _, r in ipairs(t.rules) do count = count+r.count; end
            oList:Append(t.name.."  -  "..t.kind.." ("..count..")");
        end
        if (n) then oList:SetSelection(n-1); end
        tLayout.preview.sync();
    end

    --[[!
    @fqxn CFS.Windows.Architect.sideSelection
    @desc Allows assignment only when both a recipe and a deck placement are selected.
    !]]
    local function sideSelection()
        oAssign:Enable(oList:GetSelection() >= 0 and tLayout.kinds[oSelected] == "Deck");
    end

    --[[!
    @fqxn CFS.Windows.Architect.sideAssign
    @desc Links a recipe from the Decks tab through the same property action.
    !]]
    local function sideAssign()
        if (oList:GetSelection() < 0 or not tLayout.display[oSelected]) then return; end
        oChoice:SetSelection(oList:GetSelection()+1);
        assign();
    end

    --[[!
    @fqxn CFS.Windows.Architect.display
    @desc Updates the independent role and facing of the current placement.
    !]]
    local function display()
        local v = tLayout.display[oSelected];
        if (bLoading or not v) then return; end
        v.discard, v.up = oRole:GetSelection() == 1, oFace:GetSelection() == 1;
        sourceState(v);
        if (v.discard) then dProperties:Scroll(0,math.max(0,math.ceil((oSources:GetPosition():GetY()+oSources:GetSize():GetHeight()+24-dProperties:GetClientSize():GetHeight())/8))); end
        update();
    end

    --[[!
    @fqxn CFS.Windows.Architect.builder
    @desc Menu actions manage shared recipes. Properties actions also bind the selected deck.
    !]]
    local function builder(oEvent)
        local nID = oEvent:GetId();
        local i;
        if (nID == oList:GetId()) then
            i = oList:GetSelection()+1;
            if (i == 0) then return; end
        elseif (nID == nEdit) then
            local tNames = {};
            for j, t in ipairs(tLayout.decks) do tNames[j] = t.name.." ("..t.kind..")"; end
            local d = wx.wxSingleChoiceDialog(dFrame, "Choose a recipe", "Edit Recipe", tNames);
            if (d:ShowModal() == wx.wxID_OK) then i = d:GetSelection()+1; end
            d:Destroy();
            if (not i) then return; end
        elseif (nID == oEdit:GetId()) then
            i = tLayout.links[oSelected];
        end
        local n = DeckBuilder.show(dFrame, tLayout, i, nID == oNew:GetId() and oSelected or nil);
        if (n) then
            if (nID == oNew:GetId()) then tLayout.links[oSelected] = n; end
            refreshList(n);
            selectZone(oSelected);
        end
    end
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,sideSelection);
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_DOUBLECLICKED,builder);
    oCreate:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,builder);
    oAssign:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,sideAssign);
    oRole:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,display);
    oFace:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,display);
    oChoice:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, assign);
    oNew:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, builder);
    oEdit:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, builder);
    dFrame:Connect(nNew, wx.wxEVT_COMMAND_MENU_SELECTED, builder);
    dFrame:Connect(nEdit, wx.wxEVT_COMMAND_MENU_SELECTED, builder);
    for nIndex, oField in ipairs(tFields) do
        --[[!
        @fqxn CFS.Windows.Architect.editField
        @desc Applies a number entered with the keyboard or spinner.
        !]]
        local function editField()
            if (bLoading or bClosed) then return; end
            local t = oSelected.getBounds();
            local nValue = oField:GetValue();
            if (nValue < oField:GetMin() or nValue > oField:GetMax()) then return; end
            t[nIndex] = nValue;
            oSelected.setBounds(table.unpack(t));
            properties(nIndex);
        end
        oField:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, editField);
        oField:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, editField);
    end

    --[[!
    @fqxn CFS.Windows.Architect.save
    @desc Keeps the editor open on a write failure.
    !]]
    local function save()
        local bOK, sError = pcall(tLayout.save);
        if (not bOK) then
            wx.wxMessageBox(tostring(sError), "Cannot save layout", wx.wxOK + wx.wxICON_ERROR, dFrame);
            return false;
        end
        update();
        return true;
    end

    --[[!
    @fqxn CFS.Windows.Architect.grid
    @desc Synchronizes the toolbar and menu check state.
    !]]
    local function grid(oEvent)
        local nID = oEvent:GetId();
        if (nID == nGrid or nID == oGrid:GetId()) then
            tGrid.visible = oEvent:IsChecked();
        elseif (nID == nSnap or nID == oSnap:GetId()) then
            tGrid.snap = oEvent:IsChecked();
        elseif (nID == oRate:GetId()) then
            tGrid.zoomRate = math.max(1, math.min(oRate:GetValue(), 100));
        else
            tGrid.spacing = math.max(1, math.min(oSpacing:GetValue(), oSpacing:GetMax()));
        end
        oGrid:SetValue(tGrid.visible);
        oGridItem:Check(tGrid.visible);
        oSnap:SetValue(tGrid.snap);
        oSnapItem:Check(tGrid.snap);
        update();
    end

    --[[!
    @fqxn CFS.Windows.Architect.close
    @desc Runs the same close checks for the menu, game switch and Studio shutdown.
    !]]
    local function close()
        return bClosed or dFrame:Close();
    end

    --[[!
    @fqxn CFS.Windows.Architect.closing
    @desc Offers to save edited bounds before releasing the active game.
    !]]
    local function closing(oEvent)
        if (tLayout.changed() and oEvent:CanVeto()) then
            local nAnswer = wx.wxMessageBox("Save the layout for "..sGame.."?", "Card Forge Architect", wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION, dFrame);
            if (nAnswer == wx.wxCANCEL or (nAnswer == wx.wxYES and not save())) then
                oEvent:Veto();
                return;
            end
        end
        bClosed = true;
        tLayout.preview.close();
        tCanvas.rollMode(false);
        dSettings:Destroy();
        oState.close();
        fClosed();
        oEvent:Skip();
    end

    --[[!
    @fqxn CFS.Windows.Architect.show
    @desc Restores and raises an existing editor.
    !]]
    local function show()
        if (dFrame:IsIconized()) then dFrame:Iconize(false); end
        dFrame:Show(true);
        dFrame:Raise();
    end

    oSave:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, save);
    oGrid:Connect(wx.wxEVT_COMMAND_TOGGLEBUTTON_CLICKED, grid);
    dFrame:Connect(wx.wxID_SAVE, wx.wxEVT_COMMAND_MENU_SELECTED, save);
    dFrame:Connect(wx.wxID_CLOSE, wx.wxEVT_COMMAND_MENU_SELECTED, close);
    oSnap:Connect(wx.wxEVT_COMMAND_TOGGLEBUTTON_CLICKED, grid);
    oRate:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, grid);
    oRate:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, grid);
    oSpacing:Connect(wx.wxEVT_COMMAND_SPINCTRL_UPDATED, grid);
    oSpacing:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, grid);
    dFrame:Connect(nSnap, wx.wxEVT_COMMAND_MENU_SELECTED, grid);
    dFrame:Connect(nGrid, wx.wxEVT_COMMAND_MENU_SELECTED, grid);
    dFrame:Connect(wx.wxEVT_CLOSE_WINDOW, closing);
    refreshList();
    selectZone(oRoot);
    show();
    if (#tLayout.warnings > 0) then
        wx.wxMessageBox(table.concat(tLayout.warnings,"\n"),"Original sizes retained",wx.wxOK,dFrame);
    end
    return {frame = dFrame, tabs = oTabs, recipes = oList, assign = oAssign, role = oRole, sources = oSources, sourceTitle = oSourceTitle, face = oFace, name = oName, recipe = oChoice, objects = tButtons, roll = oRoll, colors = tColors, number = oNumber, ink = oInk, defaultInk = oDefault, material = oMaterial, options = oOptions, grid = oGrid, snap = oSnap, spacing = oSpacing, zoomRate = oRate, tree = oTree, fields = tFields, canvas = tCanvas.panel, layout = tLayout,
        show = show, close = close, save = save, selectZone = selectZone};
end

return Architect;
