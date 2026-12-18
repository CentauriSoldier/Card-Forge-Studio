--[[!
@fqxn CFS.Windows.Architect
@desc Card Forge Architect edits the active game's player profiles through an object tree, numeric properties and an interactive canvas.
!]]
local wx = require("wx");
local DieMaterial = require("Architect.DieMaterial");
local Preview = require("Windows.Architect.DeckPreview");
local Decks = require("Architect.Decks");
local DeckBuilder = require("Windows.Architect.DeckBuilder");
local Layout = require("Architect.Layout");
local Canvas = require("Windows.Architect.Canvas");
local WindowState = require("Windows.WindowState");
local ObjectMenu = require("Windows.Architect.ObjectMenu");
local Architect = {};
WindowState.register("Architect", {savePosition = true, saveSize = true, saveVisible = false});

--[[!
@fqxn CFS.Windows.Architect.loadSession
@desc Keep Studio modal during startup and release the progress dialog on errors.
!]]
local function loadSession(dParent, sGame, pArchitect)
    local dProgress = wx.wxProgressDialog("Opening Architect", "Loading layout and saved card sets for "..sGame,
        100, dParent, wx.wxPD_APP_MODAL + wx.wxPD_AUTO_HIDE);
    --[[!
    @fqxn CFS.Windows.Architect.loadSession.progress
    @desc Reserve the last step for publishing the completed catalog.
    !]]
    local function progress(nDone, nTotal, sName)
        local sText = sName and ("Card set "..(nDone+1).." of "..nTotal.." - "..sName) or "Preparing game data";
        dProgress:Update(5 + math.floor(90*nDone/math.max(1,nTotal)), sText);
    end
    --[[!
    @fqxn CFS.Windows.Architect.loadSession.loadGame
    @desc Read the layout and all saved sets before creating the editor frame.
    !]]
    local function loadGame()
        local tLayout = Layout.open(pArchitect);
        tLayout.session = require("Architect.Session").open(progress);
        tLayout.events.publish(tLayout.phases, tLayout.session.update);
        require("Architect.EngineScripts").prepare(FS.Game.Scripts);
        dProgress:Update(100, "Ready");
        return tLayout;
    end
    local bOK, vResult = pcall(loadGame);
    dProgress:Destroy();
    if (not bOK) then error(vResult, 0); end
    return vResult;
end

--[[!
@fqxn CFS.Windows.Architect.create
@desc Opens the layout belonging to one game. Unsaved changes are checked before closing.
@param any dParent Main Studio frame.
@param string sGame Game display name.
@param string pArchitect Game Architect file path captured at open time.
@param function fClosed Releases the owning window reference.
@ret table tWindow Window controls and lifecycle operations.
!]]
function Architect.create(dParent, sGame, pArchitect, fClosed)
    local tLayout = loadSession(dParent, sGame, pArchitect);
    local oModal;
    local tDeckCounts = {};
    tLayout.deckCounts = tDeckCounts;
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
    oView:Append(wx.wxID_ZOOM_FIT, "&Fit Area\tCtrl+0");
    oMenuBar:Append(oFile, "&File");
    local oObjectMenu = wx.wxMenu();
    local nDelete = wx.wxNewId();
    local oDeleteItem = oObjectMenu:Append(nDelete, "&Delete Object...");
    oObjectMenu:AppendSeparator();
    local oOrderItem = oObjectMenu:Append(wx.wxID_ANY, "Event &Order...");
    oMenuBar:Append(oObjectMenu, "&Edit");
    oMenuBar:Append(oView, "&View");
    local oHelp = wx.wxMenu();
    local oGuide = oHelp:Append(wx.wxID_ANY, "Architect &Guide");
    oMenuBar:Append(oHelp, "&Help");
    dFrame:SetMenuBar(oMenuBar);
    dFrame:CreateStatusBar();

    local dPanel = wx.wxPanel(dFrame, wx.wxID_ANY);
    local oBody, oTools = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oToolbar = wx.wxWrapSizer(wx.wxHORIZONTAL);
    oToolbar:Add(oTools, 0, wx.wxALIGN_CENTER_VERTICAL);
    local pIcons = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."../../Images/Controls/";
    local tButtons = {};

    local tToolHelp = {
        ["Architect/Grid"] = "Show or hide the grid while you arrange the table (Ctrl+G).\nUse the magnet beside it to turn snapping on or off.",
        ["Architect/Snap"] = "Line up objects with the grid as you move or resize them (Ctrl+Shift+G).\nTurn snapping off to place an edge between grid lines.",
        ["Architect/Zone"] = "Add a play area inside the selected zone. For example, make a space\non the Shared Table for a draw deck and its discard pile.",
        ["Architect/DMZ"] = "Mark part of the selected zone as off limits. Players cannot select,\ntarget or drop cards in the marked area, even if another object overlaps it.",
        ["Architect/Deck"] = "Add a deck to the selected zone. Choose a starting recipe in Properties\nto fill it, then choose which cards players can put back.",
        ["Architect/Discard"] = "Add a discard pile. It starts empty. In Properties, choose where discards\ncan come from and which cards the pile accepts.",
        ["Architect/Fan"] = "Spread cards face up so players can choose from them.\nUse a fan for a temporary offer, such as three cards to pick from.",
        ["Architect/Hand"] = "Give a player a place to keep cards between turns. By default, only\nthe owner can see the cards. Add it to a profile to give each player their own hand.",
        ["Architect/Clock"] = "Set the clock and calendar for the whole game. Preview the display\nand write code for events such as the start of a new day.",
        ["Architect/DeckGroup"] = "Deck group (unavailable)\nKeep related decks together, such as a set of supply piles.",
        ["Architect/Card"] = "Single card (unavailable)\nPlace one card on the table, such as a reference card for everyone.",
        ["Architect/Counter"] = "Number counter (unavailable)\nTrack a changing value, such as a score or remaining health.",
        ["Architect/Coin"] = "Coin (unavailable)\nFlip for heads or tails to decide between two outcomes.",
        EditCode = "Engine Scripts opens game-wide rules, shared definitions and custom Lua files.\nTo edit an object's events, double-click it on the canvas.",
        ["Architect/PlayGlobal"] = "Preview the whole table. See all seats together or switch between\nplayers to compare what each one can see.",
        ["Architect/Play"] = "Preview the game from one player's seat. Check what that player\ncan see in their own area and on the Shared Table.",
        Save = "Save the entire layout for "..sGame.." (Ctrl+S).\nThis includes the Shared Table, every profile, recipes, phases and event code.",
        ExportAll = "Export game (unavailable)\nThis tool is reserved for packaging the game for players.",
        Options = "Open Architect options to adjust the design grid, snapping and zoom.",
    };

    --[[!
    @fqxn CFS.Windows.Architect.tool
    @desc Loads the PNG companion of a toolbar SVG and assigns its tooltip.
    !]]
    local function tool(sName, sHint, bToggle, oBar, dOwner)
        local oBitmap = wx.wxBitmap(pIcons..sName..".png", wx.wxBITMAP_TYPE_PNG);
        local oButton = (bToggle and wx.wxBitmapToggleButton or wx.wxBitmapButton)(dOwner or dPanel,
            wx.wxID_ANY, oBitmap, wx.wxDefaultPosition, wx.wxSize(30, 30));
        oButton:SetName(sHint);
        oButton:SetToolTip((not oBar and tToolHelp[sName]) or sHint);
        local oTarget = oBar or oTools;
        oTarget:Add(oButton, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 1);
        return oButton;
    end

    --[[!
    @fqxn CFS.Windows.Architect.divider
    @desc Separates editing controls, card objects, dice and tokens.
    !]]
    local function divider()
        oTools:Add(wx.wxStaticLine(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(2, 24),
            wx.wxLI_VERTICAL), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT + wx.wxRIGHT, 4);
        oTools = wx.wxBoxSizer(wx.wxHORIZONTAL);
        oToolbar:Add(oTools, 0, wx.wxALIGN_CENTER_VERTICAL);
    end

    local oGrid = tool("Architect/Grid", "Show or hide the design grid (Ctrl+G)", true);
    local oSnap = tool("Architect/Snap", "Snap moves and resized edges to the grid (Ctrl+Shift+G)", true);
    oGrid:SetValue(tGrid.visible);
    oGridItem:Check(tGrid.visible);
    oSnap:SetValue(tGrid.snap);
    oSnapItem:Check(tGrid.snap);
    divider();
    tButtons.Zone = tool("Architect/Zone", "Add a zone inside the selected zone");
    tButtons.DMZ = tool("Architect/DMZ", "Add a DMZ to block part of the selected zone during play");
    tButtons.Deck = tool("Architect/Deck", "Add a deck inside the selected zone");
    tButtons.Discard = tool("Architect/Discard", "Add an empty discard inside the selected zone");
    tButtons.Fan = tool("Architect/Fan", "Add a Fan inside the selected zone");
    tButtons.Hand = tool("Architect/Hand", "Add a Hand inside the selected zone");
    divider();
    local oClock = tool("Architect/Clock", "Time and Calendar - game-wide settings and events");
    divider();
    tool("Architect/DeckGroup", "Deck group"):Enable(false);
    tool("Architect/Card", "Card"):Enable(false);
    divider();
    for _, sShape in ipairs({"Round", "Square", "Diamond", "Hex", "Triangle"}) do
        tToolHelp["Architect/"..sShape.."Token"] = sShape.." token (unavailable)\nUse a marker to show whose turn it is or which card has a bonus.";
        tool("Architect/"..sShape.."Token", sShape.." token"):Enable(false);
    end
    tool("Architect/Counter", "Number counter"):Enable(false);
    divider();
    for _, nSides in ipairs({4, 6, 8, 10, 12, 16, 20, 24, 100}) do
        tToolHelp["Architect/D"..nSides] = "Add a die with "..nSides.." sides to the selected zone.\nChoose its colors in Properties. Use View > Roll Dice to try it out.";
        tButtons["D"..nSides] = tool("Architect/D"..nSides, "Add a "..nSides.."-sided die. Use View > Roll Dice to throw it.");
    end
    tool("Architect/Coin", "Flip a coin"):Enable(false);
    divider();
    local oSource = tool("EditCode", "Engine Scripts");
    divider();
    local oTableView = tool("Architect/TableView", "Table View\nChange the player count to see how seats fit around the Shared Table.\nClick a seat to look closer without starting a game.");
    divider();
    local oGlobal = tool("Architect/PlayGlobal", "Global preview - view all seats or switch players");
    local oPlayer = tool("Architect/Play", "Player preview - stay in one seat");
    divider();
    local oSave = tool("Save", "Save layout for "..sGame.." (Ctrl+S)");
    local oExport = tool("ExportAll", "Export game (unavailable)");
    oExport:Enable(false);
    divider();
    local oOptions = tool("Options", "Architect options");
    oBody:Add(oToolbar, 0, wx.wxEXPAND + wx.wxTOP + wx.wxBOTTOM, 4);

    local dSettings = wx.wxDialog(dFrame, wx.wxID_ANY, "Architect Options", wx.wxDefaultPosition,
        wx.wxSize(880, 640), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    dSettings:SetMinSize(wx.wxSize(720, 520));
    local oContent = wx.wxBoxSizer(wx.wxVERTICAL);
    local oSettings = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oCategories = wx.wxListBox(dSettings, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {"Grid", "Zoom"});
    oCategories:SetMinSize(wx.wxSize(140, -1));
    oCategories:SetSelection(0);
    oSettings:Add(oCategories, 0, wx.wxEXPAND + wx.wxALL, 12);
    oSettings:Add(wx.wxStaticLine(dSettings, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxLI_VERTICAL),
        0, wx.wxEXPAND + wx.wxTOP + wx.wxBOTTOM, 12);
    local tPages = {};

    --[[!
    @fqxn CFS.Windows.Architect.settingsPage
    @desc Creates a category with a heading, description and editable numeric setting.
    !]]
    local function settingsPage(sTitle, sHelp, sLabel, sUnits, nMax, nValue)
        local dPage = wx.wxPanel(dSettings, wx.wxID_ANY);
        local oPage = wx.wxBoxSizer(wx.wxVERTICAL);
        local oTitle = wx.wxStaticText(dPage, wx.wxID_ANY, sTitle);
        local oFont = oTitle:GetFont();
        oFont:SetWeight(wx.wxFONTWEIGHT_BOLD);
        oFont:SetPointSize(14);
        oTitle:SetFont(oFont);
        oPage:Add(oTitle, 0, wx.wxBOTTOM, 12);
        local oHelp = wx.wxStaticText(dPage, wx.wxID_ANY, sHelp);
        oHelp:Wrap(470);
        oPage:Add(oHelp, 0, wx.wxBOTTOM, 20);
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oField = wx.wxSpinCtrl(dPage, wx.wxID_ANY, "", wx.wxDefaultPosition,
            wx.wxSize(86, -1), wx.wxSP_ARROW_KEYS, 1, nMax, nValue);
        oField:SetName(sLabel);
        oField:SetToolTip(sHelp);
        oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, sLabel), 0, wx.wxALIGN_CENTER_VERTICAL);
        oRow:Add(oField, 0, wx.wxLEFT + wx.wxRIGHT, 10);
        oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, sUnits), 0, wx.wxALIGN_CENTER_VERTICAL);
        oPage:Add(oRow, 0, wx.wxEXPAND);
        dPage:SetSizer(oPage);
        oSettings:Add(dPage, 1, wx.wxEXPAND + wx.wxALL, 16);
        tPages[#tPages + 1] = dPage;
        return oField;
    end

    local oSpacing = settingsPage("Grid", "Set the distance between grid points for this game. Use the toolbar to show the grid and enable snapping independently.",
        "Grid spacing", "table units", math.max(999, tGrid.spacing), tGrid.spacing);
    local oRate = settingsPage("Zoom", "Set how far each zoom step changes the view. Hold Ctrl and scroll to zoom around the pointer.",
        "Zoom rate", "% per step", 100, tGrid.zoomRate);
    oContent:Add(oSettings, 1, wx.wxEXPAND);
    oContent:Add(wx.wxStaticLine(dSettings, wx.wxID_ANY), 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    local oFooter = wx.wxBoxSizer(wx.wxHORIZONTAL);
    oFooter:Add(wx.wxStaticText(dSettings, wx.wxID_ANY, "Use Save Layout to keep changes for this game."), 1, wx.wxALIGN_CENTER_VERTICAL);
    local oClose = wx.wxButton(dSettings, wx.wxID_CLOSE, "Close");
    oFooter:Add(oClose, 0);
    oContent:Add(oFooter, 0, wx.wxEXPAND + wx.wxALL, 12);
    dSettings:SetSizer(oContent);

    --[[!
    @fqxn CFS.Windows.Architect.selectSettings
    @desc Shows only the selected category and keeps the navigation list in place.
    !]]
    local function selectSettings()
        for i, dPage in ipairs(tPages) do dPage:Show(i == oCategories:GetSelection() + 1); end
        dSettings:Layout();
    end
    oCategories:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, selectSettings);
    selectSettings();

    --[[!
    @fqxn CFS.Windows.Architect.showOptions
    @desc Opens the game settings as a modal dialog centered on Architect.
    !]]
    local function showOptions()
        dSettings:CentreOnParent();
        WindowState.showModal(dSettings);
    end

    --[[!
    @fqxn CFS.Windows.Architect.hideOptions
    @desc Keeps live grid changes in the layout until the user saves or discards it.
    !]]
    local function hideOptions()
        if (dSettings:IsModal()) then dSettings:EndModal(wx.wxID_CLOSE); end
    end
    --[[!
    @fqxn CFS.Windows.Architect.play
    @desc Opens a disposable preview from the current unsaved profiles.
    !]]
    local function play(oEvent)
        require("Windows.Architect.Play").show(dFrame, tLayout, oEvent:GetId() == oGlobal:GetId());
    end
    oTableView:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        require("Windows.Architect.Play").tableView(dFrame, tLayout);
    end);
    oGlobal:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, play);
    oPlayer:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, play);
    oOptions:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, showOptions);
    oClose:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, hideOptions);
    dSettings:Connect(wx.wxEVT_CLOSE_WINDOW, hideOptions);

    local oOuter = wx.wxSplitterWindow(dPanel, wx.wxID_ANY);
    local oSplit = wx.wxSplitterWindow(oOuter, wx.wxID_ANY);
    local oTabs = wxaui.wxAuiNotebook(oOuter, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize,
        wxaui.wxAUI_NB_TOP + wxaui.wxAUI_NB_TAB_MOVE + wxaui.wxAUI_NB_SCROLL_BUTTONS);
    oTabs:SetArtProvider(wxaui.wxAuiDefaultTabArt());

    local dProfiles = wx.wxPanel(oTabs, wx.wxID_ANY);
    local oProfilePane = wx.wxBoxSizer(wx.wxVERTICAL);
    local oProfile = wx.wxListBox(dProfiles, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize,
        {}, wx.wxLB_HSCROLL);
    local nCurrent, tProfileOrder = 1, {};

    --[[!
    @fqxn CFS.Windows.Architect.listProfiles
    @desc Pins the shared table above alphabetized player names without changing seat order.
    !]]
    local function fListProfiles(nSelected)
        local tNames = tLayout.profileNames();
        tProfileOrder = {[0] = 0};
        for i in ipairs(tNames) do tProfileOrder[i] = i; end

        --[[!
        @fqxn CFS.Windows.Architect.profileBefore
        @desc Compares display names using the same case folding as profile name validation.
        !]]
        local function fProfileBefore(nLeft, nRight)
            return tNames[nLeft]:lower() < tNames[nRight]:lower();
        end
        table.sort(tProfileOrder, fProfileBefore);
        oProfile:Clear();
        oProfile:Append("Shared Table");
        for nRow, nIndex in ipairs(tProfileOrder) do
            oProfile:Append(tNames[nIndex]);
            if (nIndex == nSelected) then oProfile:SetSelection(nRow); end
        end
    end
    fListProfiles(nCurrent);
    oProfile:SetToolTip("Edit the shared table or a player profile. Double-click a profile to rename it.");
    oProfilePane:Add(oProfile, 1, wx.wxEXPAND + wx.wxALL, 5);
    local oProfileBar = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oAddProfile = tool("Architect/Profile", "New player profile", false, oProfileBar, dProfiles);
    local oRename = tool("Rename", "Rename player profile", false, oProfileBar, dProfiles);
    local oRemoveProfile = tool("Delete", "Delete player profile", false, oProfileBar, dProfiles);
    local oEditProfile = tool("Architect/EditRecipe", "Edit player limits", false, oProfileBar, dProfiles);
    oProfilePane:Add(oProfileBar, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 5);
    oProfilePane:Add(wx.wxStaticLine(dProfiles, wx.wxID_ANY), 0, wx.wxEXPAND + wx.wxALL, 5);
    oProfilePane:Add(wx.wxStaticText(dProfiles, wx.wxID_ANY, "Players using this profile"), 0, wx.wxALL, 6);
    local tOptional, tPlayerCounts = {"0"}, {};
    for i = 1, 99 do tOptional[i + 1], tPlayerCounts[i] = tostring(i), tostring(i); end
    local oRoleMin = wx.wxChoice(dProfiles, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(62, -1), tOptional);
    local oRoleMax = wx.wxChoice(dProfiles, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(62, -1), tPlayerCounts);
    for i, oControl in ipairs({oRoleMin, oRoleMax}) do
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        oRow:Add(wx.wxStaticText(dProfiles, wx.wxID_ANY, i == 1 and "Minimum" or "Maximum"), 1, wx.wxALIGN_CENTER_VERTICAL);
        oRow:Add(oControl, 0, wx.wxALIGN_CENTER_VERTICAL);
        oProfilePane:Add(oRow, 0, wx.wxEXPAND + wx.wxALL, 6);
        oControl:SetToolTip("A minimum of zero makes this profile optional.");
    end
    local oTotals = wx.wxStaticText(dProfiles, wx.wxID_ANY, "");
    oProfilePane:Add(wx.wxStaticLine(dProfiles, wx.wxID_ANY), 0, wx.wxEXPAND + wx.wxALL, 5);
    oProfilePane:Add(oTotals, 0, wx.wxALL, 7);
    dProfiles:SetSizer(oProfilePane);
    oTabs:AddPage(dProfiles, "Profiles", true);
    oTabs:SetPageToolTip(0, "Choose the Shared Table for things everyone uses, like a common draw pile.\n"
        .."A profile gives each player who uses it a separate copy of that layout.\n"
        .."For example, three players using one profile each get their own hand.\n"
        .."Set the minimum and maximum to control how many players can use it.");

    local dDecks = wx.wxPanel(oTabs, wx.wxID_ANY);
    local oSide = wx.wxBoxSizer(wx.wxVERTICAL);
    local oList = wx.wxListBox(dDecks, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {}, wx.wxLB_HSCROLL);
    oList:SetToolTip("Double-click to edit a recipe. Select a deck placement and use Assign to link it.");
    local tPile = {};
    tPile.list = wx.wxListBox(dDecks,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxDefaultSize,{},wx.wxLB_HSCROLL);
    tPile.list:SetToolTip("Select a placement to edit it in its own area.");
    local oSideRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oCreate = tool("New", "New deck, booster pack or sideboard", false, oSideRow, dDecks);
    local oRenameDeck = tool("Rename", "Rename recipe", false, oSideRow, dDecks);
    local oRemoveDeck = tool("Delete", "Delete recipe", false, oSideRow, dDecks);
    local oEditRecipe = tool("Architect/EditRecipe", "Edit recipe", false, oSideRow, dDecks);
    tPile.create = tool("Architect/Discard", "New acceptance recipe for decks or discards",false,oSideRow,dDecks);
    oSideRow:AddStretchSpacer();
    local oAssign = tool("Architect/Assign", "Assign recipe to selected deck", false, oSideRow, dDecks);
    oSide:Add(wx.wxStaticText(dDecks,wx.wxID_ANY,"Recipes"),0,wx.wxLEFT+wx.wxTOP,5);
    oSide:Add(oList, 1, wx.wxEXPAND + wx.wxALL, 5);
    oSide:Add(oSideRow, 0, wx.wxEXPAND + wx.wxALL, 5);
    oSide:Add(wx.wxStaticText(dDecks,wx.wxID_ANY,"Placements"),0,wx.wxLEFT+wx.wxTOP,5);
    oSide:Add(tPile.list,1,wx.wxEXPAND+wx.wxALL,5);
    dDecks:SetSizer(oSide);
    oTabs:AddPage(dDecks, "Decks", false);
    oTabs:SetPageToolTip(1, "A recipe lists the cards a deck starts with. A placement is the actual pile\n"
        .."on the table. You can use one recipe for several separate decks.\n"
        .."Double-click a recipe to edit it, or select a placement to find it on the table.\n"
        .."An acceptance recipe controls which cards can go into a deck or discard pile.");
    local dPhases = wx.wxPanel(oTabs, wx.wxID_ANY);
    local oPhasePane, oPhaseBar = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oPhases = wx.wxListBox(dPhases, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {}, wx.wxLB_HSCROLL);
    local oAddPhase = tool("New", "New turn phase", false, oPhaseBar, dPhases);
    local oRenamePhase = tool("Rename", "Rename phase", false, oPhaseBar, dPhases);
    local oRemovePhase = tool("Delete", "Delete phase", false, oPhaseBar, dPhases);
    local oEditPhase = tool("Architect/EditRecipe", "Edit phase code and notes", false, oPhaseBar, dPhases);
    oPhasePane:Add(oPhases, 1, wx.wxEXPAND + wx.wxALL, 5);
    oPhasePane:Add(oPhaseBar, 0, wx.wxEXPAND + wx.wxALL, 5);
    dPhases:SetSizer(oPhasePane);
    oTabs:AddPage(dPhases, "Phases", false);
    oTabs:SetPageToolTip(2, "Phases tell players what happens when. Setup runs once before the first turn.\n"
        .."The other phases repeat each turn in the order shown, like Draw, Play and Discard.\n"
        .."Double-click a phase to add notes or write code that runs when it starts or ends.");
    local oLeft = wx.wxSplitterWindow(oSplit, wx.wxID_ANY);
    local dObjects = wx.wxPanel(oLeft, wx.wxID_ANY);
    local dProperties = wx.wxScrolledWindow(oLeft, wx.wxID_ANY);
    dProperties:SetScrollRate(0, 8);
    local oObjects, oProperties = wx.wxBoxSizer(wx.wxVERTICAL), wx.wxBoxSizer(wx.wxVERTICAL);
    local oTree = wx.wxTreeCtrl(dObjects, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxTR_HAS_BUTTONS + wx.wxTR_LINES_AT_ROOT + wx.wxTR_SINGLE);
    local oHeading = wx.wxStaticText(dObjects, wx.wxID_ANY, "Objects", wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxST_NO_AUTORESIZE);
    oObjects:Add(oHeading, 0, wx.wxEXPAND + wx.wxALL, 9);
    oObjects:Add(oTree, 1, wx.wxEXPAND);
    dObjects:SetSizer(oObjects);
    local oNameRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oName = wx.wxTextCtrl(dProperties, wx.wxID_ANY, "");
    oNameRow:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, "Name"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oNameRow:Add(oName, 1, wx.wxEXPAND);
    oTree:SetToolTip("Right-click to pin or lock. Unlock here. Double-click to rename. Drag unpinned placements onto zones.");
    local oDescription = wx.wxStaticText(dProperties, wx.wxID_ANY, "");
    oProperties:Add(oNameRow, 0, wx.wxEXPAND + wx.wxALL, 5);
    oProperties:Add(oDescription, 0, wx.wxLEFT + wx.wxBOTTOM, 5);
    local tFields, tItems, tZones = {}, {}, {};
    local bLoading, bClosed = false, false;
    local tCanvas;
    local tActions = {};
    local tWindow = {};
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
    oNumber:SetToolTip("Choose the number or pip pattern to recolor");
    oInk:SetMinSize(wx.wxSize(38,-1));
    oInk:SetToolTip("Override Marks for this number only");
    oNumberRow:Add(wx.wxStaticText(dProperties, wx.wxID_ANY, "No."), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 6);
    oNumberRow:Add(oNumber, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 4);
    oNumberRow:Add(oInk, 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
    local oDefault = tool("Architect/UseDefault", "Use the current Marks color for this number", false, oNumberRow, dProperties);
    oProperties:Add(oNumberRow, 0, wx.wxEXPAND);
    local oRecipe = wx.wxBoxSizer(wx.wxVERTICAL);
    local oChoice = wx.wxChoice(dProperties, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(180,-1), {});
    local oActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oNew = tool("New", "Create and assign a recipe", false, oActions, dProperties);
    local oEdit = tool("Architect/EditRecipe", "Edit recipe for every linked placement", false, oActions, dProperties);
    tPile.start = wx.wxBoxSizer(wx.wxVERTICAL);
    tPile.start:Add(wx.wxStaticText(dProperties,wx.wxID_ANY,"Starting recipe"),0,wx.wxBOTTOM,3);
    tPile.start:Add(oChoice,0,wx.wxEXPAND);
    tPile.start:Add(oActions,0,wx.wxEXPAND);
    oRecipe:Add(tPile.start,0,wx.wxEXPAND+wx.wxBOTTOM,6);
    tPile.choice = wx.wxChoice(dProperties,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(180,-1),{});
    tPile.actions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    tPile.new = tool("New","Create and assign an acceptance recipe",false,tPile.actions,dProperties);
    tPile.edit = tool("Architect/EditRecipe","Edit acceptance recipe for all linked placements",false,tPile.actions,dProperties);
    oRecipe:Add(wx.wxStaticText(dProperties,wx.wxID_ANY,"Acceptance recipe"),0,wx.wxBOTTOM,3);
    oRecipe:Add(tPile.choice,0,wx.wxEXPAND);
    oRecipe:Add(tPile.actions,0,wx.wxEXPAND+wx.wxBOTTOM,6);
    local oPair = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oRole = wx.wxStaticText(dProperties,wx.wxID_ANY,"Facing");
    local oFace = wx.wxChoice(dProperties,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(100,-1),{"Face Down","Face Up"});
    oPair:Add(oRole,0,wx.wxALIGN_CENTER_VERTICAL+wx.wxRIGHT,6);
    oPair:Add(oFace,1);
    oRecipe:Add(oPair,0,wx.wxEXPAND + wx.wxBOTTOM,6);
    local tSources = {};
    local oSourceTitle = wx.wxStaticText(dProperties,wx.wxID_ANY,"Accept cards from");
    local oSources = wx.wxCheckListBox(dProperties,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(175,76),{});
    local oSourceHint = wx.wxStaticText(dProperties,wx.wxID_ANY,"");
    oSources:SetToolTip("Check allowed sources. Profile hands apply to every player with that profile. None checked allows any source. An unassigned discard uses the last checked deck for size.");
    oRecipe:Add(oSourceTitle,0,wx.wxBOTTOM,3);
    oRecipe:Add(oSources,0,wx.wxEXPAND);
    oRecipe:Add(oSourceHint,0,wx.wxTOP+wx.wxBOTTOM,3);
    tPile.choice:SetToolTip("A card must match an accepted line and come from an allowed source.");
    oProperties:Add(oRecipe, 0, wx.wxALL + wx.wxEXPAND, 5);
    dProperties:SetSizer(oProperties);
    oLeft:SetMinimumPaneSize(258);
    oLeft:SplitHorizontally(dObjects, dProperties, 305);

    --[[!
    @fqxn CFS.Windows.Architect.treeLabel
    @desc Shows independent editing restrictions without changing the stored name.
    !]]
    local function treeLabel(oZone)
        return oZone.getName()..(oZone.isPinned() and " [Pinned]" or "")..(oZone.isLocked() and " [Locked]" or "");
    end

    --[[!
    @fqxn CFS.Windows.Architect.addZone
    @desc Maps each tree item to its own CoG object independent of label spelling.
    !]]
    local function addZone(oZone, oParent)
        local oItem = oParent and oTree:AppendItem(oParent, treeLabel(oZone)) or oTree:AddRoot(treeLabel(oZone));
        tItems[oZone] = oItem;
        tZones[oItem:GetValue()] = oZone;
        for _, oChild in ipairs(oZone.getChildZones()) do
            addZone(oChild, oItem);
        end
    end
    addZone(oRoot);
    oTree:ExpandAll();

    --[[!
    @fqxn CFS.Windows.Architect.placements
    @desc Lists every physical pile, including empty ones, in the same area order as the profile selector.
    !]]
    function tPile.placements()
        local tRows,nSelected = {},-1;
        local bChanged = false;
        for nRow = 0,#tProfileOrder do
            local tArea = tLayout.areas[tProfileOrder[nRow]];
            local tItems = {};
            for o in pairs(tArea.display) do tItems[#tItems+1] = o; end
            --[[!
            @fqxn CFS.Windows.Architect.beforePlacement
            @desc Keeps each area's placements in object order.
            !]]
            local function beforePlacement(a,b)
                return tArea.ids[a] < tArea.ids[b];
            end
            table.sort(tItems,beforePlacement);
            for _,o in ipairs(tItems) do
                local s = tArea.profile.getName().." / "..o.getName().." ("..tArea.kinds[o]..")";
                if (o == oSelected) then nSelected = #tRows; end
                if (not tPile.rows or not tPile.rows[#tRows+1] or tPile.rows[#tRows+1].label ~= s) then bChanged = true; end
                tRows[#tRows+1] = {label=s,row=nRow,object=o};
            end
        end
        if (bChanged or #tRows ~= tPile.list:GetCount()) then
            tPile.list:Clear();
            for _,t in ipairs(tRows) do tPile.list:Append(t.label); end
        end
        tPile.rows = tRows;
        if (tPile.list:GetSelection() ~= nSelected) then tPile.list:SetSelection(nSelected); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.update
    @desc Shows dirty state and refreshes the selected rectangle without disturbing text entry.
    !]]
    local function update()
        tPile.placements();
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
                oField:Enable(not oSelected.isPinned() and (nIndex < 3 or not (tLayout.display[oSelected] or tLayout.dice[oSelected])));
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
    @desc Reflects the independent source restrictions on either placement.
    !]]
    local function sourceState(v)
        oSourceHint:SetLabel(next(v.sources) and "Only checked sources" or "None checked = any source");
    end

    --[[!
    @fqxn CFS.Windows.Architect.canAssign
    @desc Starting recipes apply only to decks. Both placements accept incoming filters.
    !]]
    function tPile.canAssign()
        local o = tLayout.decks[oList:GetSelection()+1];
        return o ~= nil and tLayout.display[oSelected] ~= nil and (o.kind == "Acceptance" or not oSelected.isDiscard());
    end

    --[[!
    @fqxn CFS.Windows.Architect.checkSources
    @desc Uses placement identity rather than editable names for the checked list.
    !]]
    local function checkSources()
        local v = tLayout.display[oSelected];
        if (bLoading or not v) then return; end
        local tAllowed = {};
        for i, o in ipairs(tSources) do tAllowed[o] = oSources:IsChecked(i-1); end
        local ok,s = tLayout.setDisplay(oSelected,v.up,tAllowed);
        if (not ok) then
            for i, o in ipairs(tSources) do oSources:Check(i-1,v.sources[o] == true); end
            wx.wxMessageBox(s,"Cannot fit discard",wx.wxOK,dFrame);
            return;
        end
        sourceState(tLayout.display[oSelected]);
        properties();
    end
    oSources:Connect(wx.wxEVT_COMMAND_CHECKLISTBOX_TOGGLED,checkSources);

    --[[!
    @fqxn CFS.Windows.Architect.selectZone
    @desc Synchronizes the tree selection, description and rectangle controls.
    !]]
    local function selectZone(oZone)
        if (not oZone or bLoading) then return; end
        oSelected = oZone;
        local bEdit = not oRoll:IsChecked();
        local bDelete = bEdit and tLayout.canDelete(oZone);
        oDeleteItem:Enable(bDelete);
        local bCanAdd = bEdit and tLayout.container(oZone);
        for _, oButton in pairs(tButtons) do oButton:Enable(bCanAdd); end
        bLoading = true;
        oTree:SelectItem(tItems[oZone]);
        oName:ChangeValue(oZone.getName());
        local bDeck = tLayout.display[oZone] ~= nil;
        oRecipe:ShowItems(bDeck);
        oTabs:Enable(not oRoll:IsChecked());
        oAssign:Enable(tPile.canAssign());
        if (bDeck) then
            local v = tLayout.display[oZone];
            local tLabels;
            tSources,tLabels = tLayout.sources(oZone);
            oSources:Clear();
            for i, o in ipairs(tSources) do
                oSources:Append(tLabels[o] or o.getName());
                oSources:Check(i-1,v.sources[o] == true);
            end
            sourceState(v);
            oFace:SetSelection(v.up and 1 or 0);
            oRecipe:Show(tPile.start,not v.discard,true);
            oChoice:Clear();
            tPile.choice:Clear();
            oChoice:Append("Unassigned");
            tPile.choice:Append("Any card");
            tPile.starts,tPile.filters = {},{};
            local nStart,nFilter = 0,0;
            for i, t in ipairs(tLayout.decks) do
                if (t.kind == "Acceptance") then
                    tPile.choice:Append(t.name);
                    tPile.filters[#tPile.filters+1] = i;
                    if (oZone.getAcceptance() == t) then nFilter = #tPile.filters; end
                else
                    oChoice:Append(t.name.." ("..t.kind..")");
                    tPile.starts[#tPile.starts+1] = i;
                    if (tLayout.links[oZone] == i) then nStart = #tPile.starts; end
                end
            end
            tPile.choice:SetSelection(nFilter);
            tPile.edit:Enable(nFilter > 0);
            oChoice:SetSelection(nStart);
            oEdit:Enable(nStart > 0);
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
        tActions[sKind] = addObject;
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
    oOuter:SplitVertically(oSplit, oTabs, -285);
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
            oTree:SetItemText(tItems[oSelected], treeLabel(oSelected));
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

    --[[!
    @fqxn CFS.Windows.Architect.rebuild
    @desc Rebuilds the active profile tree and selects a valid placement.
    !]]
    local function rebuild(oZone)
        bLoading = true;
        oTree:DeleteAllItems();
        tItems, tZones = {}, {};
        addZone(oRoot);
        oTree:ExpandAll();
        bLoading = false;
        selectZone(oZone);
    end

    local oMoving;
    --[[!
    @fqxn CFS.Windows.Architect.beginMove
    @desc Allows dragging user placements, leaving the table and its required zones anchored.
    !]]
    local function beginMove(oEvent)
        oMoving = tZones[oEvent:GetItem():GetValue()];
        if (tLayout.kinds[oMoving] and not oMoving.isPinned()) then oEvent:Allow(); else oMoving = nil; end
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
        rebuild(oZone);
    end
    oTree:Connect(wx.wxEVT_COMMAND_TREE_BEGIN_DRAG, beginMove);
    oTree:Connect(wx.wxEVT_COMMAND_TREE_END_DRAG, endMove);

    --[[!
    @fqxn CFS.Windows.Architect.focusName
    @desc Starts editing the selected object's name from either menu.
    !]]
    local function focusName()
        oName:SetFocus();
        oName:SelectAll();
    end

    --[[!
    @fqxn CFS.Windows.Architect.deleteObject
    @desc Confirms leaf deletion and warns about any discard restrictions that would be lifted.
    !]]
    local function deleteObject()
        if (bClosed or bLoading or oMoving or oRoll:IsChecked() or tCanvas.panel:HasCapture()) then return; end
        local oTarget = oSelected;
        local bAllowed, sWarning = tLayout.canDelete(oTarget);
        if (not bAllowed) then dFrame:SetStatusText(sWarning); return; end
        local sQuestion = "Delete "..oTarget.getName().." from "..tLayout.profile.getName().."?"..sWarning;
        if (wx.wxMessageBox(sQuestion, "Delete Object", wx.wxYES_NO + wx.wxNO_DEFAULT + wx.wxICON_WARNING, dFrame) ~= wx.wxYES) then return; end
        local oParent = tLayout.remove(oTarget);
        tCanvas.activate();
        rebuild(oParent);
    end

    --[[!
    @fqxn CFS.Windows.Architect.objectKey
    @desc Handles the configured shortcut only in the tree and canvas.
    !]]
    local function objectKey(oEvent)
        if (not oRoll:IsChecked() and CFS.Keybinds.Matches("Architect", "Delete", oEvent)) then
            deleteObject();
        else
            oEvent:Skip();
        end
    end

    --[[!
    @fqxn CFS.Windows.Architect.access
    @desc Applies the selected placement's access, targeting and spread settings.
    !]]
    function tActions.access()
        if (not oRoll:IsChecked() and tLayout.kinds[oSelected] ~= "DMZ" and not tLayout.dice[oSelected] and require("Windows.Architect.Access").show(dFrame, oSelected, tLayout.profileNames(), tLayout.shared)) then update(); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.pin
    @desc Toggles local geometry protection and updates the active controls.
    !]]
    function tActions.pin()
        oSelected.setPinned(not oSelected.isPinned());
        oTree:SetItemText(tItems[oSelected], treeLabel(oSelected));
        properties();
    end

    --[[!
    @fqxn CFS.Windows.Architect.lock
    @desc Toggles canvas click-through while retaining the tree selection.
    !]]
    function tActions.lock()
        oSelected.setLocked(not oSelected.isLocked());
        oTree:SetItemText(tItems[oSelected], treeLabel(oSelected));
        update();
    end

    --[[!
    @fqxn CFS.Windows.Architect.code
    @desc Edit callbacks on the placement selected in the tree or canvas.
    @ret void none No return value.
    !]]
    function tActions.code()
        if (oSelected and require("Windows.Architect.Events").edit(dFrame, tLayout, oSelected)) then update(); end
    end

    dFrame:Connect(oOrderItem:GetId(), wx.wxEVT_COMMAND_MENU_SELECTED, function()
        if (require("Windows.Architect.Events").order(dFrame, tLayout)) then update(); end
    end);

    --[[!
    @fqxn CFS.Windows.Architect.context
    @desc Selects the clicked object before opening the shared popup.
    !]]
    local function context(dOwner, oZone, bCode)
        if (not oZone or not tItems[oZone] or oRoll:IsChecked() or oMoving) then return; end
        if (dOwner ~= oTree and oZone.isLocked()) then return; end
        selectZone(oZone);
        if (bCode) then tActions.code(); return; end
        ObjectMenu.show(dOwner, tActions, tButtons.Zone:IsEnabled(), oDeleteItem:IsEnabled(), oZone, dOwner == oTree, not tLayout.dice[oZone] and tLayout.kinds[oZone] ~= "DMZ");
    end

    --[[!
    @fqxn CFS.Windows.Architect.treeContext
    @desc Resolves a tree item to its current placement.
    !]]
    local function treeContext(oEvent)
        local oItem = oEvent:GetItem();
        if (oItem:IsOk()) then context(oTree, tZones[oItem:GetValue()]); end
    end

    tActions.rename, tActions.remove = focusName, deleteObject;
    tLayout.context = context;
    oTree:Connect(wx.wxEVT_COMMAND_TREE_ITEM_RIGHT_CLICK, treeContext);
    oTree:Connect(wx.wxEVT_KEY_DOWN, objectKey);
    tCanvas.panel:Connect(wx.wxEVT_KEY_DOWN, objectKey);
    dFrame:Connect(nDelete, wx.wxEVT_COMMAND_MENU_SELECTED, deleteObject);

    --[[!
    @fqxn CFS.Windows.Architect.showLimits
    @desc Shows the selected role limits and the derived game range.
    !]]
    local function showLimits()
        local sHeading = "Objects ["..tLayout.profile.getName().."]";
        oHeading:SetLabel((sHeading:gsub("&", "&&")));
        oHeading:SetToolTip(sHeading);
        oRemoveProfile:Enable(not tLayout.shared and oProfile:GetCount() > 2);
        oRename:Enable(not tLayout.shared);
        oEditProfile:Enable(not tLayout.shared);
        oRoleMin:Enable(not tLayout.shared);
        oRoleMax:Enable(not tLayout.shared);
        local nLow, nHigh = tLayout.limits();
        oTotals:SetLabel(nLow > nHigh and "Too many required players" or
            "Game total: "..nLow..(nLow == nHigh and "" or " to "..nHigh)..(nHigh == 1 and " player" or " players"));
        dProfiles:Layout();
        if (tLayout.shared) then
            oRoleMin:SetSelection(-1);
            oRoleMax:SetSelection(-1);
            return;
        end
        nLow, nHigh = tLayout.profile.limits();
        oRoleMin:SetSelection(nLow);
        oRoleMax:SetSelection(nHigh-1);
    end

    --[[!
    @fqxn CFS.Windows.Architect.changeLimits
    @desc Rejects reversed limits without changing the other profiles.
    !]]
    local function changeLimits()
        if (tLayout.shared) then return; end
        local nRequired, nAllowed = oRoleMin:GetSelection(), oRoleMax:GetSelection()+1;
        local nOther = 0;
        for i = 1, #tLayout.profileNames() do
            if (i ~= nCurrent) then nOther = nOther + tLayout.selectProfile(i).profile.limits(); end
        end
        if (nRequired + nOther > 99 or nRequired > nAllowed) then
            showLimits();
            dFrame:SetStatusText(nRequired > nAllowed and "Minimum cannot exceed maximum." or "Profile minimums cannot total more than 99 players.");
            return;
        end
        tLayout.profile.limits(nRequired, nAllowed);
        showLimits();
        update();
    end

    --[[!
    @fqxn CFS.Windows.Architect.switchProfile
    @desc Rebinds the canvas and tree without saving or discarding pending changes.
    !]]
    local function switchProfile()
        if (oRoll:IsChecked()) then
            for nRow, nIndex in pairs(tProfileOrder) do
                if (nIndex == nCurrent) then oProfile:SetSelection(nRow); break; end
            end
            return;
        end
        local nSelected = tProfileOrder[oProfile:GetSelection()];
        if (not nSelected) then return; end
        nCurrent = nSelected;
        tLayout.preview.close();
        local tSession = tLayout.session;
        tLayout.session = nil;
        tLayout = tLayout.selectProfile(nCurrent);
        tLayout.session = tSession;
        tLayout.deckCounts = tDeckCounts;
        tWindow.layout, oRoot = tLayout, tLayout.root;
        tLayout.preview = Preview.create(tLayout, rendered);
        tLayout.context = context;
        tCanvas.activate(tLayout);
        showLimits();
        rebuild(oRoot);
        tLayout.preview.sync();
    end

    --[[!
    @fqxn CFS.Windows.Architect.profileName
    @desc Creates or renames a profile with a unique display name.
    !]]
    local function profileName(oEvent)
        local bRename = oEvent:GetId() ~= oAddProfile:GetId();
        if (bRename and tLayout.shared) then return; end
        local sName = wx.wxGetTextFromUser("Player profile name", bRename and "Rename Player Profile" or "New Player Profile",
            bRename and tLayout.profile.getName() or "", dFrame);
        if (sName == "") then return; end
        local bOK, vResult;
        if (bRename) then
            bOK, vResult = pcall(tLayout.renameProfile, nCurrent, sName);
        else
            bOK, vResult = pcall(tLayout.addProfile, sName);
        end
        if (not bOK) then
            wx.wxMessageBox(tostring(vResult), "Player Profile", wx.wxOK + wx.wxICON_WARNING, dFrame);
            return;
        end
        fListProfiles(bRename and nCurrent or vResult);
        if (bRename) then showLimits(); update(); else switchProfile(); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.confirmRemoval
    @desc Requires explicit confirmation for an entire profile, phase or recipe.
    !]]
    local function confirmRemoval(sQuestion)
        return wx.wxMessageBox(sQuestion, "Confirm deletion", wx.wxYES_NO + wx.wxNO_DEFAULT + wx.wxICON_WARNING, dFrame) == wx.wxYES;
    end

    --[[!
    @fqxn CFS.Windows.Architect.deleteProfile
    @desc Switches to the nearest remaining profile after removing the current template.
    !]]
    local function deleteProfile()
        if (tLayout.shared or oProfile:GetCount() <= 2 or not confirmRemoval("Delete "..tLayout.profile.getName().." and all of its objects?")) then return; end
        local bOK, sReason = pcall(tLayout.removeProfile, nCurrent);
        if (not bOK) then
            wx.wxMessageBox(tostring(sReason), "Cannot delete profile", wx.wxOK + wx.wxICON_WARNING, dFrame);
            return;
        end
        local nRow = oProfile:GetSelection();
        fListProfiles();
        oProfile:SetSelection(math.min(nRow, oProfile:GetCount()-1));
        switchProfile();
    end

    --[[!
    @fqxn CFS.Windows.Architect.editProfile
    @desc Focuses the selected profile's inline seat range editor.
    !]]
    local function editProfile()
        oRoleMin:SetFocus();
    end

    --[[!
    @fqxn CFS.Windows.Architect.phaseSelection
    @desc Explains timing and protects Setup from deletion and renaming.
    !]]
    local function phaseSelection()
        local oPhase = tLayout.phases[oPhases:GetSelection()+1];
        local bRegular = oPhase and not oPhase.isSetup();
        oRenamePhase:Enable(not not bRegular);
        oRemovePhase:Enable(not not bRegular);
        oEditPhase:Enable(oPhase ~= nil);
        oPhases:SetToolTip(bRegular and "Runs each turn. Double-click to edit code and notes." or
            "Setup is required and runs once before the first turn, even when empty. Double-click to edit code and notes.");
    end

    --[[!
    @fqxn CFS.Windows.Architect.phaseAction
    @desc Updates the shared phase list and its optional designer notes.
    !]]
    local function phaseAction(oEvent)
        local nID, i = oEvent:GetId(), oPhases:GetSelection()+1;
        local oPhase = tLayout.phases[i];
        local bOK, sReason = true, nil;
        if (nID == oAddPhase:GetId() or nID == oRenamePhase:GetId()) then
            local bNew = nID == oAddPhase:GetId();
            local sName = wx.wxGetTextFromUser("Phase name", bNew and "New Phase" or "Rename Phase",
                bNew and "" or oPhase.getName(), dFrame);
            if (sName == "") then return; end
            if (bNew) then
                bOK, sReason = pcall(tLayout.phaseName, sName);
                i = #tLayout.phases;
            else
                bOK, sReason = pcall(tLayout.phaseName, sName, i);
            end
        elseif (nID == oRemovePhase:GetId()) then
            if (oPhase.isSetup() or not confirmRemoval("Delete phase "..oPhase.getName().." and all its phase-specific code?")) then return; end
            tLayout.removePhase(i);
            i = math.min(i, #tLayout.phases);
        else
            if (not require("Windows.Architect.Events").phase(dFrame, tLayout, i)) then return; end
        end
        if (not bOK) then wx.wxMessageBox(tostring(sReason), "Phase", wx.wxOK + wx.wxICON_WARNING, dFrame); return; end
        tLayout.events.publish(tLayout.phases, tLayout.session.update);
        oPhases:Clear();
        for _, o in ipairs(tLayout.phases) do oPhases:Append(o.getName()); end
        oPhases:SetSelection(i-1);
        phaseSelection();
        update();
    end

    for _, o in ipairs(tLayout.phases) do oPhases:Append(o.getName()); end
    oPhases:SetSelection(0);
    phaseSelection();
    oPhases:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, phaseSelection);
    oPhases:Connect(wx.wxEVT_COMMAND_LISTBOX_DOUBLECLICKED, phaseAction);
    for _, oButton in ipairs({oAddPhase, oRenamePhase, oRemovePhase, oEditPhase}) do
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, phaseAction);
    end
    oRemoveProfile:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, deleteProfile);
    oEditProfile:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, editProfile);
    showLimits();
    for _, oControl in ipairs({oRoleMin, oRoleMax}) do
        oControl:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, changeLimits);
    end
    --[[!
    @fqxn CFS.Windows.Architect.visitPlacement
    @desc Opens the owning area and selects the requested object by identity.
    !]]
    function tPile.visit()
        local t = tPile.rows[tPile.list:GetSelection()+1];
        if (not t or oRoll:IsChecked() or bLoading) then return; end
        if (t.row ~= oProfile:GetSelection()) then
            oProfile:SetSelection(t.row);
            switchProfile();
        end
        selectZone(t.object);
    end
    tPile.list:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,tPile.visit);
    oProfile:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, switchProfile);
    oAddProfile:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, profileName);
    oRename:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, profileName);
    oProfile:Connect(wx.wxEVT_COMMAND_LISTBOX_DOUBLECLICKED, profileName);

    --[[!
    @fqxn CFS.Windows.Architect.assign
    @desc Selects or clears a saved recipe on a deck placement.
    !]]
    local function assign()
        if (bLoading or tLayout.kinds[oSelected] ~= "Deck") then return; end
        local i = tPile.starts[oChoice:GetSelection()] or 0;
        local ok,s = tLayout.checkRecipe(nil,tLayout.decks[i],oSelected);
        if (not ok) then
            selectZone(oSelected);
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
        local tCatalog = tLayout.session.catalog;
        for i, t in ipairs(tLayout.decks) do
            local count = 0;
            for _, r in ipairs(t.rules) do
                if (t.kind == "Acceptance") then count = #t.rules.." rules"; break; end
                local n = Decks.quantity(r,tCatalog);
                if (not n) then count = "?"; break; end
                count = count+n;
            end
            tDeckCounts[i] = count;
            oList:Append(t.name.."  -  "..t.kind.." ("..count..")");
        end
        local bAvailable = #tLayout.decks > 0;
        if (bAvailable) then oList:SetSelection((n or 1)-1); end
        oEditRecipe:Enable(bAvailable);
        oRenameDeck:Enable(bAvailable);
        oRemoveDeck:Enable(bAvailable);
        tLayout.preview.sync();
    end

    --[[!
    @fqxn CFS.Windows.Architect.sideSelection
    @desc Allows assignment only when both a recipe and a deck placement are selected.
    !]]
    local function sideSelection()
        oAssign:Enable(tPile.canAssign());
    end

    --[[!
    @fqxn CFS.Windows.Architect.sideAssign
    @desc Links a recipe from the Decks tab through the same property action.
    !]]
    local function sideAssign()
        if (not tPile.canAssign()) then return; end
        local i = oList:GetSelection()+1;
        if (tLayout.decks[i].kind == "Acceptance") then
            oSelected.setAcceptance(tLayout.decks[i]);
            selectZone(oSelected);
        else
            for nRow,nIndex in ipairs(tPile.starts) do
                if (i == nIndex) then oChoice:SetSelection(nRow); assign(); return; end
            end
        end
    end

    --[[!
    @fqxn CFS.Windows.Architect.display
    @desc Updates facing without changing the placement kind.
    !]]
    local function display()
        local v = tLayout.display[oSelected];
        if (bLoading or not v) then return; end
        local ok,s = tLayout.setDisplay(oSelected,oFace:GetSelection() == 1);
        if (not ok) then
            oFace:SetSelection(v.up and 1 or 0);
            wx.wxMessageBox(s,"Cannot fit discard",wx.wxOK,dFrame);
            return;
        end
        v = tLayout.display[oSelected];
        properties();
        sourceState(v);
    end

    --[[!
    @fqxn CFS.Windows.Architect.acceptance
    @desc Changes the incoming filter independently from starting cards and dimensions.
    !]]
    function tPile.acceptance()
        if (bLoading or not tLayout.display[oSelected]) then return; end
        local i = tPile.filters[tPile.choice:GetSelection()];
        oSelected.setAcceptance(tLayout.decks[i]);
        tPile.edit:Enable(i ~= nil);
        update();
    end

    --[[!
    @fqxn CFS.Windows.Architect.builder
    @desc Menu actions manage shared recipes. Properties actions also bind the selected deck.
    !]]
    local function builder(oEvent)
        local nID = oEvent:GetId();
        local i;
        if (nID == oList:GetId() or nID == oEditRecipe:GetId()) then
            i = oList:GetSelection()+1;
            if (i == 0) then return; end
        elseif (nID == oEdit:GetId()) then
            i = tLayout.links[oSelected];
        elseif (nID == tPile.edit:GetId()) then
            i = tPile.filters[tPile.choice:GetSelection()];
        end
        local bAcceptance = nID == tPile.new:GetId() or nID == tPile.create:GetId();
        local n = DeckBuilder.show(dFrame, tLayout, i, nID == oNew:GetId() and oSelected or nil, bAcceptance);
        if (n) then
            if (nID == oNew:GetId()) then tLayout.links[oSelected] = n; end
            if (nID == tPile.new:GetId()) then oSelected.setAcceptance(tLayout.decks[n]); end
            refreshList(n);
            selectZone(oSelected);
        end
    end
    --[[!
    @fqxn CFS.Windows.Architect.changeRecipe
    @desc Renames a shared recipe or removes an unassigned one without disturbing placements.
    !]]
    local function changeRecipe(oEvent)
        local i = oList:GetSelection()+1;
        local oRecipe = tLayout.decks[i];
        if (not oRecipe) then return; end
        if (oEvent:GetId() == oRenameDeck:GetId()) then
            local sName = wx.wxGetTextFromUser("Recipe name", "Rename Recipe", oRecipe.name, dFrame):match("^%s*(.-)%s*$");
            if (sName == "" or sName == oRecipe.name) then return; end
            for j, oOther in ipairs(tLayout.decks) do
                if (i ~= j and sName:lower() == oOther.name:lower()) then
                    wx.wxMessageBox("Enter a unique name.", "Rename Recipe", wx.wxOK + wx.wxICON_WARNING, dFrame);
                    return;
                end
            end
            local tDraft = oRecipe.draft();
            tDraft.name = sName;
            if (oRecipe.kind == "Acceptance") then
                tLayout.setAcceptanceRecipe(i,CFS.Architect.AcceptanceRecipe(tDraft));
            else
                tLayout.decks[i] = CFS.Architect.DeckRecipe(tDraft);
            end
        else
            if (not confirmRemoval("Delete recipe "..oRecipe.name.."?")) then return; end
            local bOK, sReason = pcall(tLayout.removeRecipe, i);
            if (not bOK) then wx.wxMessageBox(tostring(sReason), "Delete Recipe", wx.wxOK + wx.wxICON_WARNING, dFrame); return; end
            i = math.min(i, #tLayout.decks);
        end
        refreshList(i);
        selectZone(oSelected);
    end
    oRenameDeck:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, changeRecipe);
    oRemoveDeck:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, changeRecipe);
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,sideSelection);
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_DOUBLECLICKED,builder);
    oCreate:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,builder);
    oAssign:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,sideAssign);
    tPile.new:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,builder);
    tPile.edit:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,builder);
    tPile.create:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,builder);
    tPile.choice:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,tPile.acceptance);
    oFace:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,display);
    oChoice:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, assign);
    oNew:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, builder);
    oEdit:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, builder);
    oEditRecipe:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, builder);
    for nIndex, oField in ipairs(tFields) do
        --[[!
        @fqxn CFS.Windows.Architect.editField
        @desc Applies a number entered with the keyboard or spinner.
        !]]
        local function editField()
            if (bLoading or bClosed or oSelected.isPinned()) then return; end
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
        if (tWindow.sourceEditor and not tWindow.sourceEditor.close()) then
            if (oEvent:CanVeto()) then oEvent:Veto(); end
            return;
        end
        if (tLayout.changed() and oEvent:CanVeto()) then
            local nAnswer = wx.wxMessageBox("Save the layout for "..sGame.."?", "Card Forge Architect", wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION, dFrame);
            if (nAnswer == wx.wxCANCEL or (nAnswer == wx.wxYES and not save())) then
                oEvent:Veto();
                return;
            end
        end
        if (tWindow.guide) then tWindow.guide.close(); end
        bClosed = true;
        if (oModal) then oModal:delete(); oModal = nil; end
        tLayout.session = nil;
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

    --[[!
    @fqxn CFS.Windows.Architect.openSource
    @desc Reuse one gameplay source editor for the lifetime of this window.
    @ret void none No return value.
    !]]
    local function openSource()
        if (tWindow.sourceEditor) then
            local dSource = tWindow.sourceEditor.frame;
            if (dSource:IsIconized()) then dSource:Iconize(false); end
            tWindow.sourceEditor.show();
            return;
        end
        local bOK, vEditor = pcall(function()
            return require("Windows.Architect.SourceEditor").create(dFrame, tLayout.session, function()
                tWindow.sourceEditor = nil;
            end);
        end);
        if (bOK) then tWindow.sourceEditor = vEditor; else require("Errors").report(vEditor); end
    end
    oClock:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        local bOK, vSaved = pcall(require("Windows.Architect.Events").clock, dFrame, tLayout);
        if (not bOK) then require("Errors").report(vSaved);
        elseif (vSaved) then update(); end
    end);
    dFrame:Connect(oGuide:GetId(), wx.wxEVT_COMMAND_MENU_SELECTED, function()
        if (tWindow.guide) then tWindow.guide.show(); return; end
        local bOK, vGuide = pcall(function()
            return require("Windows.ManualGuide").create(dFrame, {
                architect = true,
                onClose = function() tWindow.guide = nil; end,
            });
        end);
        if (bOK) then tWindow.guide = vGuide; else require("Errors").report(vGuide); end
    end);
    oSource:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, openSource);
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
    tWindow = {heading = oHeading, phases = oPhases, newPhase = oAddPhase, renamePhase = oRenamePhase, deletePhase = oRemovePhase,
        editPhase = oEditPhase, deleteProfile = oRemoveProfile, editProfile = oEditProfile, renameDeck = oRenameDeck,
        clock = oClock, source = oSource, tableView = oTableView, globalPlay = oGlobal, playerPlay = oPlayer, export = oExport,
        deleteDeck = oRemoveDeck, editDeck = oEditRecipe, newDeck = oCreate, profiles = oProfile, newProfile = oAddProfile, renameProfile = oRename, totals = oTotals, profileMin = oRoleMin, profileMax = oRoleMax, deleteObject = oDeleteItem, frame = dFrame, tabs = oTabs, recipes = oList, assign = oAssign, placements = tPile.list, acceptance = tPile.choice, newAcceptance = tPile.new, editAcceptance = tPile.edit, sources = oSources, sourceTitle = oSourceTitle, face = oFace, name = oName, recipe = oChoice, objects = tButtons, roll = oRoll, colors = tColors, number = oNumber, ink = oInk, defaultInk = oDefault, material = oMaterial, options = oOptions, settings = dSettings, categories = oCategories, grid = oGrid, snap = oSnap, spacing = oSpacing, zoomRate = oRate, tree = oTree, fields = tFields, canvas = tCanvas.panel, layout = tLayout,
        show = show, close = close, save = save, selectZone = selectZone};
    oModal = wx.wxWindowDisabler(dFrame);
    return tWindow;
end

return Architect;
