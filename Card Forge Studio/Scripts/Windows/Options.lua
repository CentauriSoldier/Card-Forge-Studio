--[[!
@fqxn CFS.Windows.Options
@desc
<section aria-label="Options overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">Options</h2><p style="font-size:1.15rem;margin:0">Options puts application preferences and project information in one place.</p></div>
<h3>How it fits into your work</h3><p>Choose sections for windows, Forge, grids, game information, and card-set information. Card Set contains the Background and Print Profile tabs. Forge contains guide and preview controls.</p>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.Forge">Forge</a></h3><p style="margin:0">Forge is the visual workbench that turns selected card data and drawing instructions into artwork.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.GridStyle">GridStyle</a></h3><p style="margin:0">GridStyle keeps row stripes, text, and index colors consistent between data windows.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.WindowState">WindowState</a></h3><p style="margin:0">WindowState remembers useful native-window choices outside game folders.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.Documentation">Documentation</a></h3><p style="margin:0">This helper keeps generated documentation names aligned when a game or card set is renamed.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">Grid color samples preview draft choices. Apply and OK commit settings; Cancel does not commit new choices.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual methods, inputs, and results.</p>
</section>
!]]

-- Categorized application options and guide controls.
local wx = require("wx");
local GridStyle = require("Windows.GridStyle");
local WindowState = require("Windows.WindowState");
local Options = {};
WindowState.register("Options", {savePosition = true, saveSize = true, saveVisible = false});

--[[!
@fqxn CFS.Windows.Options.Private.Functions.center
@desc Centers on a shown parent or within the primary display when the parent is unavailable for centering.
@param any dDialog Dialog.
@param any dParent Parent.
@vis private
!]]
local function center(dDialog, dParent)
    if (dParent:IsShown() and not dParent:IsIconized()) then dDialog:CentreOnParent();
    else
        local oDisplay = wx.wxDisplay(0); local oScreen = oDisplay:GetClientArea(); local oSize = dDialog:GetSize();
        dDialog:Move(oScreen:GetX() + math.floor((oScreen:GetWidth() - oSize:GetWidth()) / 2), oScreen:GetY() + math.floor((oScreen:GetHeight() - oSize:GetHeight()) / 2));
        oDisplay:delete();
    end
end

-- Edit only known metadata keys and retain unrelated sections and values.
--[[!
@fqxn CFS.Windows.Options.Private.Functions.metadata
@desc Updates requested SETTINGS keys while preserving other INI text and its newline style.
@param any sText Text.
@param any tValues Values.
@vis private
!]]
local function metadata(sText, tValues)
    local sNewline = sText:find("\r\n", 1, true) and "\r\n" or "\n";
    local tLines, tSeen, bSettings, bFound = {}, {}, false, false;
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.missing
    @desc Appends requested metadata keys not already written in the SETTINGS section.
    @vis private
    !]]
    local function missing()
        for _, tValue in ipairs(tValues) do
            if (not tSeen[tValue[1]]) then tLines[#tLines + 1] = tValue[1].."="..tValue[2]; tSeen[tValue[1]] = true; end
        end
    end
    local sSource = sText:gsub("\r\n", "\n");
    if (sSource:sub(-1) ~= "\n") then sSource = sSource.."\n"; end
    for sLine in sSource:gmatch("(.-)\n") do
        local sSection = sLine:match("^%s*%[([^%]]+)%]%s*$");
        if (sSection) then
            if (bSettings) then missing(); end
            bSettings = sSection:upper() == "SETTINGS"; bFound = bFound or bSettings;
        end
        if (bSettings) then
            local sKey = sLine:match("^%s*([^=;#]+)%s*=");
            if (sKey) then
                sKey = sKey:match("^%s*(.-)%s*$");
                for _, tValue in ipairs(tValues) do
                    if (sKey:lower() == tValue[1]:lower()) then
                        if (sLine:match("=%s*(.-)%s*$") ~= tValue[2]) then sLine = sLine:match("^(%s*)")..sKey.."="..tValue[2]; end
                        tSeen[tValue[1]] = true;
                    end
                end
            end
        end
        tLines[#tLines + 1] = sLine;
    end
    if (not bFound) then tLines[#tLines + 1] = "[SETTINGS]"; end
    missing();
    return table.concat(tLines, sNewline)..(sText:sub(-1) == "\n" and sNewline or "");
end

--[[!
@fqxn CFS.Windows.Options.Functions.togglePrintOverlay
@desc Persist the active set's shortcut toggle through the same guarded metadata writer as Apply.
@param CardSet oCardSet Active card set.
!]]
function Options.togglePrintOverlay(oCardSet)
    local pInfo = FS.CardSet.GetInfoINIPath(oCardSet.GetGameUUID(), oCardSet.GetUUID());
    assert(pInfo and pInfo == FS.CardSet.Info, "The active card set changed.");
    local tModel = require("Windows.Editors.Common").model({{name = "Card Set", path = pInfo, kind = "ini"}});
    local sProfile, bEnabled, nOpacity = FS.CardSet.GetPrintOverlay(pInfo, oCardSet);
    tModel.files[1].text = metadata(tModel.files[1].original, {
        {"PrintOverlayProfile", sProfile}, {"PrintOverlayEnabled", bEnabled and "0" or "1"},
        {"PrintOverlayOpacity", tostring(nOpacity)},
    });
    tModel.save();
end

--[[!
@fqxn CFS.Windows.Options.Functions.create
@pulsarlua function Options.create
@desc Creates application, Forge, game, and card-set options with staged metadata changes and protected Apply handling.
@param any dParent Parent window.
@param any tContext Context.
!]]
function Options.create(dParent, tContext)
    tContext = tContext or {};
    local dDialog = wx.wxDialog(dParent, wx.wxID_ANY, "Options", wx.wxDefaultPosition, wx.wxSize(880, 640),
        wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    dDialog:SetMinSize(wx.wxSize(720, 520));
    local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    local oBody = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local tNames = {"General", "Windows", "Forge", "Grids", "Game", "Card Set", "Manual Editor", "Key Map"};
    table.sort(tNames, function(sLeft, sRight)
        if (sLeft == "General" or sRight == "General") then return sLeft == "General" and sRight ~= "General"; end
        return sLeft < sRight;
    end);
    local tPageIndices = {};
    for nIndex, sName in ipairs(tNames) do tPageIndices[sName] = nIndex; end
    local oCategories = wx.wxListBox(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tNames);
    local nWidth = 110;
    for _, sName in ipairs(tNames) do local nText = oCategories:GetTextExtent(sName); nWidth = math.max(nWidth, nText + 32); end
    oCategories:SetMinSize(wx.wxSize(nWidth, -1));
    oBody:Add(oCategories, 0, wx.wxEXPAND + wx.wxALL, 12);
    oBody:Add(wx.wxStaticLine(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxLI_VERTICAL), 0, wx.wxEXPAND + wx.wxTOP + wx.wxBOTTOM, 12);
    local dContent = wx.wxPanel(dDialog, wx.wxID_ANY);
    local oContent = wx.wxBoxSizer(wx.wxVERTICAL); dContent:SetSizer(oContent);
    oBody:Add(dContent, 1, wx.wxEXPAND + wx.wxALL, 12);
    local tPages, tControls, tBooks = {}, {}, {};
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.page
    @desc Creates an options page with a title and description.
    @param any sTitle Title.
    @param any sDescription Description.
    @vis private
    !]]
    local function page(sTitle, sDescription, bScroll)
        local dPage = bScroll and wx.wxScrolledWindow(dContent, wx.wxID_ANY) or wx.wxPanel(dContent, wx.wxID_ANY);
        if (bScroll) then dPage:SetScrollRate(0, 12); end
        local oPage = wx.wxBoxSizer(wx.wxVERTICAL);
        local oTitle = wx.wxStaticText(dPage, wx.wxID_ANY, sTitle);
        local oFont = oTitle:GetFont(); oFont:SetWeight(wx.wxFONTWEIGHT_BOLD); oFont:SetPointSize(14); oTitle:SetFont(oFont);
        oPage:Add(oTitle, 0, wx.wxBOTTOM, 12);
        local oDescription = wx.wxStaticText(dPage, wx.wxID_ANY, sDescription); oDescription:Wrap(490);
        oPage:Add(oDescription, 0, wx.wxBOTTOM, 20);
        dPage:SetSizer(oPage); oContent:Add(dPage, 1, wx.wxEXPAND); tPages[assert(tPageIndices[sTitle], "Unknown options category: "..sTitle)] = dPage;
        return dPage, oPage;
    end
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.check
    @desc Creates a checkbox initialized from the current option value.
    @param any dPage Page.
    @param any oPage Page.
    @param any sLabel Label.
    @param any bValue Value.
    @vis private
    !]]
    local function check(dPage, oPage, sLabel, bValue)
        local oControl = wx.wxCheckBox(dPage, wx.wxID_ANY, sLabel); oControl:SetValue(not not bValue);
        oPage:Add(oControl, 0, wx.wxBOTTOM, 14); return oControl;
    end
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.field
    @desc Creates a labeled text field initialized from the current option value.
    @param any dPage Page.
    @param any oPage Page.
    @param any sLabel Label.
    @param any sValue Value.
    @vis private
    !]]
    local function field(dPage, oPage, sLabel, sValue)
        oPage:Add(wx.wxStaticText(dPage, wx.wxID_ANY, sLabel), 0, wx.wxBOTTOM, 6);
        local oControl = wx.wxTextCtrl(dPage, wx.wxID_ANY, tostring(sValue or ""));
        oPage:Add(oControl, 0, wx.wxEXPAND + wx.wxBOTTOM, 14); return oControl;
    end
    local dPage, oPage = page("General", "Choose startup behavior and how external data changes are handled.");
    tControls.loadLastGame = check(dPage, oPage, "Load last game automatically at startup",
        INIFile.GetValue(FS.AppCFG, "Settings", "LoadLastGame") ~= "0");
    tControls.loadLastCardSet = check(dPage, oPage, "Load last card set automatically whenever a game is opened",
        INIFile.GetValue(FS.AppCFG, "Settings", "LoadLastCardSet") ~= "0");
    tControls.csv = check(dPage, oPage, "Automatically reload external CSV changes",
        INIFile.GetValue(FS.AppCFG, "Settings", "ExternalCSVChanges") == "automatic");
    local oWarning = wx.wxStaticText(dPage, wx.wxID_ANY, "Automatic reload replaces unsaved Base Data edits. Turn it off to ask before reloading.");
    oWarning:Wrap(490); oPage:Add(oWarning, 0, wx.wxBOTTOM, 12);
    dPage, oPage = page("Windows", "Control how visible application windows come forward.");
    tControls.raise = check(dPage, oPage, "Bring other visible app windows forward when selecting an app window", WindowState.getRaiseTogether());
    dPage, oPage = page("Forge", "Adjust guides, preview controls and text caching.");
    local oForgeBook = wx.wxNotebook(dPage, wx.wxID_ANY);
    local dGuides = wx.wxScrolledWindow(oForgeBook, wx.wxID_ANY);
    local oGuides = wx.wxBoxSizer(wx.wxVERTICAL);
    local tCardColors = {
        {key = "backgroundColor", setting = "ForgeBackgroundColor", label = "Surrounding Background", default = "#232323"},
        {key = "canvasColor", setting = "ForgeCanvasColor", label = "Card Canvas", default = "#FFFFFF"},
    };
    local tForgeColors = {
        {key = "horizontalColor", setting = "HorizontalGuideColor", label = "Horizontal guide", default = "#00DCFF"},
        {key = "verticalColor", setting = "VerticalGuideColor", label = "Vertical guide", default = "#00DCFF"},
        {key = "horizontalCenterColor", setting = "HorizontalCenterColor", label = "Horizontal centerline", default = "#FFC800"},
        {key = "verticalCenterColor", setting = "VerticalCenterColor", label = "Vertical centerline", default = "#FFC800"},
    };
    local function colorPicker(dTarget, oTarget, tColor, sColor)
        local oRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oPicker = wx.wxColourPickerCtrl(dTarget, wx.wxID_ANY, wx.wxColour(sColor));

        tControls[tColor.key] = oPicker;
        oRow:Add(wx.wxStaticText(dTarget, wx.wxID_ANY, tColor.label), 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 16);
        oRow:Add(oPicker, 0);
        oTarget:Add(oRow, 0, wx.wxEXPAND + wx.wxALL, 12);
    end
    for _, tColor in ipairs(tForgeColors) do
        local sSaved = INIFile.GetValue(FS.AppCFG, "Settings", tColor.setting);
        colorPicker(dGuides, oGuides, tColor, sSaved:match("^#%x%x%x%x%x%x$") and sSaved or tColor.default);
    end
    local sHelp = "Guides mark a position on the card; centerlines mark its midpoint.\nThe Utility Overlay option shows or hides all lines.\n\n";
    for _, tBinding in ipairs(CFS.Keybinds.Entries("Forge Guides")) do
        sHelp = sHelp..(tBinding.current == "" and "Unassigned" or tBinding.current)..": "..tBinding.label..".\n";
    end
    sHelp = sHelp.."\nEdit these bindings in Key Map > Forge Guides.\nLeft click copies coordinates from the top-left; right click copies negative coordinates from the bottom-right.";
    local oHelp = wx.wxStaticText(dGuides, wx.wxID_ANY, sHelp);

    oHelp:Wrap(450);
    oGuides:Add(oHelp, 0, wx.wxEXPAND + wx.wxALL, 12);
    dGuides:SetSizer(oGuides);
    dGuides:SetScrollRate(0, 10);
    oForgeBook:AddPage(dGuides, "Guides");
    local dPreview = wx.wxPanel(oForgeBook, wx.wxID_ANY);
    local oPreview = wx.wxBoxSizer(wx.wxVERTICAL);

    dPreview:SetSizer(oPreview);
    for _, tLine in ipairs({{"overlay", "Utility Overlay"}, {"horizontalCenter", "Horizontal Centerline"}, {"verticalCenter", "Vertical Centerline"}}) do
        tControls[tLine[1]] = check(dPreview, oPreview, tLine[2], tContext.state and tContext.state[tLine[1]]);
    end
    if (not tContext.state or not tContext.cardSet) then dPreview:Enable(false); end
    oForgeBook:AddPage(dPreview, "Preview");
    local dTextCache = wx.wxPanel(oForgeBook, wx.wxID_ANY);
    local oTextCacheLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    local TextEffects = require("TextEffects");
    local oFreeMemory = wx.wxGetFreeMemory();
    local nFreeBytes = tonumber(oFreeMemory:ToString());
    oFreeMemory:delete();
    local bMemoryKnown = nFreeBytes and nFreeBytes >= 0;
    local nStepBytes = 128000000;
    local nCurrentSteps = math.floor(TextEffects.GetCacheBudget() / nStepBytes);
    local nMaximumSteps = bMemoryKnown and math.floor(nFreeBytes / nStepBytes) or nCurrentSteps;
    local oTextCacheLabel = wx.wxStaticText(dTextCache, wx.wxID_ANY, "");
    oTextCacheLayout:Add(oTextCacheLabel, 0, wx.wxALL, 12);
    local oTextCacheBudget = wx.wxSlider(dTextCache, wx.wxID_ANY,
        math.min(nCurrentSteps, nMaximumSteps), 0, math.max(1, nMaximumSteps));
    oTextCacheBudget:Enable(bMemoryKnown and nMaximumSteps > 0);
    tControls.textCacheBudget = oTextCacheBudget;
    local function labelTextCache()
        local nBytes = oTextCacheBudget:GetValue() * nStepBytes;
        oTextCacheLabel:SetLabel(string.format("Text-effect cache budget: %d MB (%.3f GB)", nBytes / 1000000, nBytes / 1000000000));
    end
    oTextCacheBudget:Connect(wx.wxEVT_SCROLL_CHANGED, labelTextCache);
    oTextCacheBudget:Connect(wx.wxEVT_SCROLL_THUMBTRACK, labelTextCache);
    labelTextCache();
    oTextCacheLayout:Add(oTextCacheBudget, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    local nUsedBytes, nEntries = TextEffects.GetCacheUsage();
    local sMemory = bMemoryKnown and string.format("Available system memory when opened: %.2f GB", nFreeBytes / 1000000000) or "Available system memory could not be determined; budget editing is unavailable.";
    sMemory = sMemory..string.format("\nEstimated retained cache: %.3f GB (%d results)", nUsedBytes / 1000000000, nEntries);
    local oTextCacheInfo = wx.wxStaticText(dTextCache, wx.wxID_ANY, sMemory);
    oTextCacheInfo:Wrap(450);
    oTextCacheLayout:Add(oTextCacheInfo, 0, wx.wxALL, 12);
    local oTextCacheHelp = wx.wxStaticText(dTextCache, wx.wxID_ANY,
        "Retains text effects after drawing them, so revisiting cached text is quicker. New text still needs rendering. Each step is 128 MB; zero disables retention. Memory is used as needed, not reserved or preloaded.\n\nThe estimate includes bitmap and graphics-copy pixels. Active drawing and native object overhead are additional; this does not limit total application memory. Apply releases cached results above a reduced budget.");
    oTextCacheHelp:Wrap(450);
    oTextCacheLayout:Add(oTextCacheHelp, 0, wx.wxALL, 12);
    dTextCache:SetSizer(oTextCacheLayout);
    oForgeBook:AddPage(dTextCache, "Text Cache");
    oPage:Add(oForgeBook, 1, wx.wxEXPAND);

    local sPrintProfile;
    local tLayerNames = {"Cut", "Bleed", "Safe"};
    local tUnitNames = {"Pixels", "Inches", "Millimeters"};
    local function selectedUnits()
        local tUnits = {};
        for _, sUnit in ipairs(tUnitNames) do
            tUnits[sUnit] = tControls.printUnits[sUnit]:GetValue();
        end
        return tUnits;
    end
    local function showMeasurements()
        local tUnits = selectedUnits();
        return tUnits.Pixels or tUnits.Inches or tUnits.Millimeters;
    end
    local function printPage(oBook, pInfo)
        local dPrint = wx.wxScrolledWindow(oBook, wx.wxID_ANY);
        dPrint:SetScrollRate(12, 12);
        local oPrintLayout = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oPrintLists = wx.wxBoxSizer(wx.wxVERTICAL);
        local oProof = wx.wxBoxSizer(wx.wxVERTICAL);
        local bEnabled, nPrintOpacity, _, tPrintUnits, tPrintLayers;
        sPrintProfile, bEnabled, nPrintOpacity, _, tPrintUnits, tPrintLayers = FS.CardSet.GetPrintOverlay(pInfo, tContext.cardSet);
        local dProof = wx.wxPanel(dPrint, wx.wxID_ANY);
        dProof:SetMinSize(wx.wxSize(456, 404));
        local oSample = wx.wxStaticBitmap(dProof, wx.wxID_ANY, wx.wxBitmap(456, 404, 24));
        local oHint = wx.wxStaticText(dPrint, wx.wxID_ANY, "");
        local tCache, tShown, nRow = {}, nil, 2;
        local function preview(bResize)
            if (not tShown) then
                oSample:Hide();
                oHint:SetLabel("Select a print profile to preview it.");
            else
                local bOK, vBitmap = pcall(require("Windows.PrintPreview").render,
                    tShown, true, nRow, dPrint:GetFont(), tCache,
                    dProof:GetClientSize():GetWidth(), dProof:GetClientSize():GetHeight());
                if (bOK) then
                    oSample:SetBitmap(vBitmap);
                    vBitmap:delete();
                    oSample:Show();
                    local sHint = "Click a row to measure it. L / T = left / top. R / B = right / bottom.";
                    oHint:SetLabel(sHint.."\nMeasurements use outer bounds. Gaps vary at curves and corners.");
                else
                    oSample:Hide();
                    oHint:SetLabel("Cannot display preview.");
                    oHint:SetToolTip(tostring(vBitmap));
                end
            end
            if (bResize ~= true) then dPrint:Layout(); dPrint:FitInside(); end
        end
        dProof:Connect(wx.wxEVT_SIZE, function(oEvent)
            if (tShown) then preview(true); end
            oEvent:Skip();
        end);
        oSample:Connect(wx.wxEVT_LEFT_UP, function(oEvent)
            local nIndex = math.floor((oEvent:GetY() - oSample:GetSize():GetHeight() + 135) / 19) + 1;
            if (nIndex >= 1 and nIndex <= 7) then nRow = nIndex; preview(); end
        end);
        tControls.printSample = oSample;
        local tPrintCategories, tPrintErrors = require("PrintOverlays").load();
        local tCategoryNames = {};
        for _, tCategory in ipairs(tPrintCategories) do tCategoryNames[#tCategoryNames + 1] = tCategory.Name; end
        local oPrintCategory = wx.wxListBox(dPrint, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tCategoryNames);
        local oPrintProfile = wx.wxListBox(dPrint, wx.wxID_ANY);
        local oPrintEnabled = wx.wxCheckBox(dPrint, wx.wxID_ANY, "Show Print Overlay");
        oPrintEnabled:SetValue(bEnabled);
        local oPrintOpacityLabel = wx.wxStaticText(dPrint, wx.wxID_ANY, "Overlay opacity: "..nPrintOpacity.."%");
        local oPrintOpacity = wx.wxSlider(dPrint, wx.wxID_ANY, nPrintOpacity, 0, 100);
        oPrintOpacity:SetName("Print profile overlay opacity");
        oPrintOpacity:SetToolTip("Preview only. 100% preserves the original profile appearance; 0% hides its fills and outlines.");
        --[[!
        @fqxn CFS.Windows.Options.Private.Functions.previewPrintOpacity
        @desc Update the draft percentage label. Forge reloads saved preferences on Apply or OK.
        !]]
        oPrintOpacity:Connect(wx.wxEVT_COMMAND_SLIDER_UPDATED, function()
            local nOpacity = oPrintOpacity:GetValue();
            oPrintOpacityLabel:SetLabel("Overlay opacity: "..nOpacity.."%");
        end);
        tControls.printOpacity = oPrintOpacity;
        oPrintLists:Add(oPrintEnabled, 0, wx.wxBOTTOM, 6);
        local oLayers = wx.wxBoxSizer(wx.wxHORIZONTAL);
        tControls.printLayers = {};
        for _, sLayer in ipairs(tLayerNames) do
            local oLayer = wx.wxCheckBox(dPrint, wx.wxID_ANY, sLayer);
            oLayer:SetValue(tPrintLayers[sLayer]);
            tControls.printLayers[sLayer] = oLayer;
            oLayers:Add(oLayer, 0, wx.wxRIGHT, 6);
        end
        tControls.printLayers.Cut:SetToolTip("Show the cut line and finished dimensions.");
        tControls.printLayers.Bleed:SetToolTip("Show the bleed area and upload and bleed dimensions.");
        tControls.printLayers.Safe:SetToolTip("Show the safe outline, inner margin and their dimensions.");
        oPrintLists:Add(oLayers, 0, wx.wxBOTTOM, 8);
        oPrintLists:Add(wx.wxStaticText(dPrint, wx.wxID_ANY, "Forge measurement units"), 0, wx.wxBOTTOM, 4);
        tControls.printUnits = {};
        for _, sUnit in ipairs(tUnitNames) do
            local oUnit = wx.wxCheckBox(dPrint, wx.wxID_ANY, sUnit);
            oUnit:SetValue(tPrintUnits[sUnit]);
            oUnit:Connect(wx.wxEVT_COMMAND_CHECKBOX_CLICKED, function() preview(); end);
            tControls.printUnits[sUnit] = oUnit;
            oPrintLists:Add(oUnit, 0, wx.wxBOTTOM, 4);
        end
        oPrintLists:Add(oPrintOpacityLabel, 0);
        oPrintLists:Add(oPrintOpacity, 0, wx.wxEXPAND + wx.wxBOTTOM, 6);
        oPrintLists:Add(wx.wxStaticText(dPrint, wx.wxID_ANY, "Category"), 0, wx.wxBOTTOM, 4);
        oPrintCategory:SetMinSize(wx.wxSize(165, 54));
        oPrintLists:Add(oPrintCategory, 0, wx.wxEXPAND + wx.wxBOTTOM, 8);
        oPrintLists:Add(wx.wxStaticText(dPrint, wx.wxID_ANY, "Print Profile"), 0, wx.wxBOTTOM, 4);
        oPrintProfile:SetMinSize(wx.wxSize(165, 128));
        oPrintLists:Add(oPrintProfile, 1, wx.wxEXPAND);
        local oPrintNote = wx.wxStaticText(dPrint, wx.wxID_ANY, "Shortcut: "..CFS.Keybinds.Get("Forge", "PrintOverlay"));
        oPrintNote:SetToolTip("Change the global shortcut in Key Map. The sample keeps the overlay visible and dims it while measuring.");
        oPrintLists:Add(oPrintNote, 0, wx.wxTOP, 6);
        if (#tPrintErrors > 0) then
            oPrintNote:SetLabel("Profile errors (hover)");
            oPrintNote:SetToolTip(table.concat(tPrintErrors, "\n"));
        end
        oProof:Add(dProof, 1, wx.wxEXPAND);
        oProof:Add(oHint, 0, wx.wxTOP, 3);
        oPrintLayout:Add(oPrintLists, 0, wx.wxEXPAND + wx.wxALL, 8);
        oPrintLayout:Add(oProof, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 8);
        local function fSelectPrintCategory(nIndex)
            oPrintProfile:Clear();
            tShown = nil;
            local tCategory = tPrintCategories[nIndex + 1];
            for nProfile, tProfile in ipairs(tCategory and tCategory.Profiles or {}) do
                oPrintProfile:Append(tProfile.Name);
                if (tProfile.ID == sPrintProfile) then oPrintProfile:SetSelection(nProfile - 1); tShown = tProfile; end
            end
            preview();
        end
        for nCategory, tCategory in ipairs(tPrintCategories) do
            for _, tProfile in ipairs(tCategory.Profiles) do
                if (tProfile.ID == sPrintProfile) then oPrintCategory:SetSelection(nCategory - 1); end
            end
        end
        if (oPrintCategory:GetSelection() < 0 and #tPrintCategories > 0) then oPrintCategory:SetSelection(0); end
        fSelectPrintCategory(oPrintCategory:GetSelection());
        oPrintCategory:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function() fSelectPrintCategory(oPrintCategory:GetSelection()); end);
        oPrintProfile:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function()
            local tCategory = tPrintCategories[oPrintCategory:GetSelection() + 1];
            local tProfile = tCategory and tCategory.Profiles[oPrintProfile:GetSelection() + 1];
            if (tProfile) then sPrintProfile, tShown = tProfile.ID, tProfile; preview(); end
        end);
        dPrint:SetSizer(oPrintLayout);
        dPrint:FitInside();
        oBook:AddPage(dPrint, "Print Profile");
        tControls.printCategory, tControls.printProfile, tControls.printEnabled = oPrintCategory, oPrintProfile, oPrintEnabled;
    end
    dPage, oPage = page("Key Map", "Application shortcuts by context. Edit current bindings using Ctrl, Alt, Shift and a key; leave blank to unassign. Apply saves overrides only.");
    local oKeyBook = wx.wxNotebook(dPage, wx.wxID_ANY);
    local tKeyControls = {};
    for _, sContext in ipairs(CFS.Keybinds.Contexts()) do
        local dKeys = wx.wxScrolledWindow(oKeyBook, wx.wxID_ANY);
        local oRows = wx.wxFlexGridSizer(0, 4, 8, 10); oRows:AddGrowableCol(0, 1); oRows:AddGrowableCol(2, 1);
        tKeyControls[sContext] = {};
        for _, sHeading in ipairs({"Action", "Default", "Current", ""}) do oRows:Add(wx.wxStaticText(dKeys, wx.wxID_ANY, sHeading), 0, wx.wxALL, 4); end
        for _, tBinding in ipairs(CFS.Keybinds.Entries(sContext)) do
            local oCurrent = wx.wxTextCtrl(dKeys, wx.wxID_ANY, tBinding.current);
            local oReset = wx.wxButton(dKeys, wx.wxID_ANY, "Reset");
            tKeyControls[sContext][tBinding.id] = oCurrent;
            oRows:Add(wx.wxStaticText(dKeys, wx.wxID_ANY, tBinding.label), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
            oRows:Add(wx.wxStaticText(dKeys, wx.wxID_ANY, tBinding.default == "" and "Unassigned" or tBinding.default), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxALL, 4);
            oRows:Add(oCurrent, 1, wx.wxEXPAND + wx.wxALL, 4); oRows:Add(oReset, 0, wx.wxALL, 4);
            oReset:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() oCurrent:ChangeValue(CFS.Keybinds.Default(sContext, tBinding.id)); end);
        end
        dKeys:SetSizer(oRows); dKeys:SetScrollRate(0, 12); oKeyBook:AddPage(dKeys, sContext);
    end
    oPage:Add(oKeyBook, 1, wx.wxEXPAND + wx.wxALL, 4);
    tControls.keybindings = tKeyControls;

    dPage, oPage = page("Grids", "Shared row colors and text editing preferences for data grids.");
    local oDoubleClickRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oDoubleClickText = wx.wxChoice(dPage, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize,
        {"Select all text", "Place caret at clicked position"});
    oDoubleClickText:SetSelection(INIFile.GetValue(FS.AppCFG, "Grids", "DoubleClickTextEditing") == "caret" and 1 or 0);
    oDoubleClickRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, "Double-click text editing"), 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 16);
    oDoubleClickRow:Add(oDoubleClickText, 0, wx.wxALIGN_CENTER_VERTICAL);
    oPage:Add(oDoubleClickRow, 0, wx.wxEXPAND + wx.wxBOTTOM, 14);
    tControls.doubleClickTextEditing = oDoubleClickText;
    local tGridColors = GridStyle.get();
    tControls.gridColors = {};

    for _, tDefinition in ipairs(GridStyle.definitions) do
        local oRow    = wx.wxBoxSizer(wx.wxHORIZONTAL);
        local oPicker = wx.wxColourPickerCtrl(dPage, wx.wxID_ANY, wx.wxColour(tGridColors[tDefinition.key]));

        tControls.gridColors[tDefinition.key] = oPicker;
        oRow:Add(wx.wxStaticText(dPage, wx.wxID_ANY, tDefinition.label), 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 16);
        oRow:Add(oPicker, 0, wx.wxALIGN_CENTER_VERTICAL);
        oPage:Add(oRow, 0, wx.wxEXPAND + wx.wxBOTTOM, 14);
    end

    -- Fixed sample data makes color comparisons consistent across openings.
    local tSamples = {
        {"Ember Fox", "Creature", "3"},
        {"Moonlit Grove", "Location", "5"},
        {"Copper Compass", "Item", "2"},
        {"Winter Spark", "Spell", "4"},
    };
    local oGridPreview = wx.wxGrid(dPage, wx.wxID_ANY);

    oGridPreview:CreateGrid(4, 3);
    oGridPreview:EnableEditing(false);
    oGridPreview:SetRowLabelSize(42);
    oGridPreview:SetColLabelSize(26);
    oGridPreview:SetColLabelValue(0, "Name");
    oGridPreview:SetColLabelValue(1, "Type");
    oGridPreview:SetColLabelValue(2, "Cost");

    for nRow, tValues in ipairs(tSamples) do
        oGridPreview:SetRowLabelValue(nRow - 1, tostring(nRow));

        for nColumn, sValue in ipairs(tValues) do
            oGridPreview:SetCellValue(nRow - 1, nColumn - 1, sValue);
        end
    end

    oGridPreview:AutoSizeColumns(false);

    -- Fit the four sample rows exactly instead of exposing the unused grid canvas.
    local nPreviewWidth  = oGridPreview:GetRowLabelSize() + 4;
    local nPreviewHeight = oGridPreview:GetColLabelSize() + 4;

    for nColumn = 0, 2 do
        nPreviewWidth = nPreviewWidth + oGridPreview:GetColSize(nColumn);
    end

    for nRow = 0, 3 do
        nPreviewHeight = nPreviewHeight + oGridPreview:GetRowSize(nRow);
    end

    oGridPreview:SetMinSize(wx.wxSize(nPreviewWidth, nPreviewHeight));
    oGridPreview:SetMaxSize(wx.wxSize(nPreviewWidth, nPreviewHeight));
    oPage:Add(wx.wxStaticText(dPage, wx.wxID_ANY, "Live Preview — changes are saved only with Apply or OK."), 0, wx.wxTOP + wx.wxBOTTOM, 8);
    oPage:Add(oGridPreview, 0, wx.wxALIGN_LEFT);
    tControls.gridPreview = oGridPreview;

    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.previewGridColors
    @desc Repaints fixed sample rows from unsaved picker values without modifying preferences or data windows.
    @vis private
    !]]
    local function previewGridColors()
        local tColors = {};

        for _, tDefinition in ipairs(GridStyle.definitions) do
            tColors[tDefinition.key] = tControls.gridColors[tDefinition.key]:GetColour();
        end

        oGridPreview:BeginBatch();
        oGridPreview:SetLabelBackgroundColour(tColors.index);
        oGridPreview:SetLabelTextColour(tColors.indexText);

        for nRow = 0, 3 do
            local bPrimary = nRow % 2 == 0;

            for nColumn = 0, 2 do
                oGridPreview:SetCellBackgroundColour(nRow, nColumn, bPrimary and tColors.primary or tColors.secondary);
                oGridPreview:SetCellTextColour(nRow, nColumn, bPrimary and tColors.primaryText or tColors.secondaryText);
            end
        end

        oGridPreview:EndBatch();
        oGridPreview:ForceRefresh();
    end

    for _, tDefinition in ipairs(GridStyle.definitions) do
        tControls.gridColors[tDefinition.key]:Connect(wx.wxEVT_COMMAND_COLOURPICKER_CHANGED, previewGridColors);
    end

    previewGridColors();

    local tFiles = {};
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.info
    @desc Creates game or card-set metadata controls backed by a staged source model.
    @param any sTitle Title.
    @param any pInfo Info.
    @param any bCardSet Card set.
    @vis private
    !]]
    local function info(sTitle, pInfo, bCardSet)
        local dInfo, oInfo = page(sTitle, bCardSet and "Set the name, dimensions, backgrounds and print profile for this card set."
            or "The name of the loaded game. Other game configuration is available in Game > Edit Source.", not bCardSet);
        if (not pInfo or pInfo == "" or not wx.wxFileExists(pInfo)) then
            oInfo:Add(wx.wxStaticText(dInfo, wx.wxID_ANY, "Load a "..(bCardSet and "card set" or "game").." to edit these settings."), 0);
            return;
        end
        tFiles[#tFiles + 1] = {name = sTitle, path = pInfo, kind = "ini"};
        local tInfo = {index = #tFiles};
        if (bCardSet) then
            local oBook = wx.wxNotebook(dInfo, wx.wxID_ANY);
            oInfo:Add(oBook, 1, wx.wxEXPAND);
            dInfo = wx.wxPanel(oBook, wx.wxID_ANY);
            oInfo = wx.wxBoxSizer(wx.wxVERTICAL);
            dInfo:SetSizer(oInfo);
            oBook:AddPage(dInfo, "General");
            local dBackground = wx.wxPanel(oBook, wx.wxID_ANY);
            local oBackground = wx.wxBoxSizer(wx.wxVERTICAL);
            dBackground:SetSizer(oBackground);
            oBook:AddPage(dBackground, "Background");
            for _, tColor in ipairs(tCardColors) do
                colorPicker(dBackground, oBackground, tColor, FS.CardSet.GetBackgroundColor(pInfo, tColor.setting));
            end
            local oNote = wx.wxStaticText(dBackground, wx.wxID_ANY, "Card Canvas sets the background for previews and PNG exports. Surrounding Background changes only the workspace outside the card.");
            oNote:Wrap(450);
            oBackground:Add(oNote, 0, wx.wxALL, 12);
            printPage(oBook, pInfo);
            tBooks["Card Set"] = oBook;
        end
        tInfo.name = field(dInfo, oInfo, "Name", INIFile.GetValue(pInfo, "SETTINGS", "Name"));
        if (bCardSet) then
            tInfo.width = field(dInfo, oInfo, "Card width (pixels)", INIFile.GetValue(pInfo, "SETTINGS", "CardWidth"));
            tInfo.height = field(dInfo, oInfo, "Card height (pixels)", INIFile.GetValue(pInfo, "SETTINGS", "CardHeight"));
        end
        if (not bCardSet) then
            local dDocs = wx.wxPanel(dInfo, wx.wxID_ANY);
            local oDocs = wx.wxStaticBoxSizer(wx.wxVERTICAL, dDocs, "Docs");
            dDocs:SetSizer(oDocs);
            oInfo:Add(dDocs, 0, wx.wxEXPAND + wx.wxTOP, 12);
            --[[!
            @fqxn CFS.Windows.Options.Private.Functions.docChoice
            @desc Creates a game-specific documentation theme selector initialized from saved metadata.
            @param string sLabel Display label.
            @param string sSetting Metadata key.
            @param table tNames Supported theme names.
            @param string sDefault Default theme name.
            @vis private
            !]]
            local function docChoice(sLabel, sSetting, tNames, sDefault)
                oDocs:Add(wx.wxStaticText(dDocs, wx.wxID_ANY, sLabel), 0, wx.wxBOTTOM, 6);
                local oChoice = wx.wxChoice(dDocs, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tNames);
                local sSaved = INIFile.GetValue(pInfo, "SETTINGS", sSetting);
                if (sSaved == "") then sSaved = sDefault; end
                assert(oChoice:SetStringSelection(sSaved), "Unknown saved documentation theme: "..sSaved);
                oDocs:Add(oChoice, 0, wx.wxEXPAND + wx.wxBOTTOM, 12);
                return oChoice;
            end
            tInfo.docsTheme = docChoice("Documentation page theme", "DocsTheme", {"ALUCARD", "CATPPUCCIN_FRAPPE", "CATPPUCCIN_LATTE", "CATPPUCCIN_MACCHIATO", "CATPPUCCIN_MOCHA", "DRACULA", "GRUVBOX_DARK", "GRUVBOX_LIGHT", "MIDNIGHT_BLUE", "NORD", "ROSE_PINE", "ROSE_PINE_DAWN", "ROSE_PINE_MOON", "SOLARIZED_DARK", "SOLARIZED_LIGHT", "SYNTHWAVE_PROTOCOL", "TOKYO_NIGHT", "TOKYO_NIGHT_MOON", "TOKYO_NIGHT_STORM", "ZENBURN"}, "MIDNIGHT_BLUE");
            tInfo.docsPrism = docChoice("Code highlighting theme", "DocsPrismTheme", {"COY", "DARK", "DEFAULT", "FUNKY", "OKAIDIA", "SOLARIZED_LIGHT", "TOMORROW_NIGHT", "TWILIGHT"}, "OKAIDIA");
            tInfo.docsStudio = check(dDocs, oDocs, "Include Card Forge Studio API documentation", INIFile.GetValue(pInfo, "SETTINGS", "DocsIncludeStudio"):lower() == "true");
            tInfo.docsPlugins = check(dDocs, oDocs, "Include plugin documentation", INIFile.GetValue(pInfo, "SETTINGS", "IncludePlugins"):lower() == "true");
            oDocs:Add(wx.wxStaticText(dDocs, wx.wxID_ANY, "Save source edits before rebuilding."), 0, wx.wxBOTTOM, 12);
            -- Prism 1.30.0 color samples from its published themes; browser shadows and textures are not rendered here.
            local tPrismColors = {
                COY = {text = "#000000", background = "#fdfdfd", comment = "#7D8B99", keyword = "#1990b8", string = "#2f9c0a"},
                DARK = {text = "#ffffff", background = "#4c4033", comment = "#998066", keyword = "#d1949e", string = "#bde052"},
                DEFAULT = {text = "#000000", background = "#f5f2f0", comment = "#708090", keyword = "#0077aa", string = "#669900"},
                FUNKY = {text = "#ffffff", background = "#000000", comment = "#aaaaaa", keyword = "#ff1493", string = "#ffff00"},
                OKAIDIA = {text = "#f8f8f2", background = "#272822", comment = "#8292a2", keyword = "#66d9ef", string = "#a6e22e"},
                SOLARIZED_LIGHT = {text = "#657b83", background = "#fdf6e3", comment = "#93a1a1", keyword = "#859900", string = "#2aa198"},
                TOMORROW_NIGHT = {text = "#cccccc", background = "#2d2d2d", comment = "#999999", keyword = "#cc99cd", string = "#7ec699"},
                TWILIGHT = {text = "#ffffff", background = "#141414", comment = "#787878", keyword = "#f9ee9a", string = "#919e6b"},
            };
            local tPageThemes = require("Dox.Builders.HTML.Themes");
            local oPreview = wx.wxHtmlWindow(dDocs, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(-1, 170));
            oPreview:SetMinSize(wx.wxSize(320, 170));
            oDocs:Add(oPreview, 0, wx.wxEXPAND + wx.wxTOP + wx.wxBOTTOM, 8);
            tInfo.docsPreview = oPreview;
            --[[!
            @fqxn CFS.Windows.Options.Private.Functions.previewDocs
            @desc Refreshes the compact documentation and syntax color sample from draft theme choices without saving them. Browser-specific shadows and textures are omitted.
            @vis private
            !]]
            local function previewDocs()
                local sTheme = Dox.THEME[tInfo.docsTheme:GetStringSelection()].Value;
                local tColors = {};
                for sKey, sValue in tPageThemes[sTheme].css:gmatch("%-%-([%w%-]+):%s*(#[%x]+)") do tColors[sKey] = sValue; end
                local tCode = tPrismColors[tInfo.docsPrism:GetStringSelection()];
                local sHTML = '<html><body bgcolor="'..tColors.page..'" text="'..tColors.text..'"><table width="100%" cellpadding="8" cellspacing="0"><tr><td bgcolor="'..tColors['surface-raised']..'"><font color="'..tColors.accent..'"><b>Documentation preview</b></font><br>A small example of your game documentation.</td></tr><tr><td bgcolor="'..tCode.background..'"><font face="Consolas" color="'..tCode.text..'"><font color="'..tCode.comment..'">-- Example game script</font><br><font color="'..tCode.keyword..'">local</font> title = <font color="'..tCode.string..'">&quot;Example Card&quot;</font><br><font color="'..tCode.keyword..'">return</font> title</font></td></tr></table></body></html>';
                tInfo.docsPreviewHTML = sHTML;
                oPreview:SetPage(sHTML);
            end
            tInfo.previewDocs = previewDocs;
            tInfo.docsTheme:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, previewDocs);
            tInfo.docsPrism:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, previewDocs);
            previewDocs();
            oDocs:Add(wx.wxStaticText(dDocs, wx.wxID_ANY, "Live color sample; browser textures and shadows may differ."), 0, wx.wxBOTTOM, 8);
        end
        tControls[bCardSet and "card" or "game"] = tInfo;
    end
    info("Game", tContext.game and FS.Game.Info, false);
    info("Card Set", tContext.cardSet and FS.CardSet.Info, true);
    dPage, oPage = page("Manual Editor", "Choose how manual source text is displayed.");
    tControls.manualLineNumbers = check(dPage, oPage, "Show line numbers",
        INIFile.GetValue(FS.AppCFG, "ManualEditor", "LineNumbers") == "1");
    if (tContext.game) then
        oPage:Add(wx.wxStaticText(dPage, wx.wxID_ANY, "Use Appearance in the Manual Editor to open the visual appearance designer."), 0, wx.wxTOP, 12);
    end
    local tModel = require("Windows.Editors.Common").model(tFiles);
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.select
    @desc Shows the selected options page and updates the category selector.
    @param any nIndex Index.
    @vis private
    !]]
    local function select(nIndex)
        for nPage, dCurrent in ipairs(tPages) do dCurrent:Show(nPage == nIndex); end
        oCategories:SetSelection(nIndex - 1);
        dContent:Layout();
        tPages[nIndex]:Layout();
        tPages[nIndex]:Refresh(true);

        if (tNames[nIndex] == "Grids") then
            -- Native picker child buttons may otherwise remain unpainted until hover.
            for _, tDefinition in ipairs(GridStyle.definitions) do
                local oPicker = tControls.gridColors[tDefinition.key]:GetPickerCtrl();

                oPicker:Refresh(true);
                oPicker:Update();
            end

            previewGridColors();
        end
    end
    oCategories:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function() select(oCategories:GetSelection() + 1); end);
    tBooks.Forge, tBooks["Key Map"] = oForgeBook, oKeyBook;
    local pGame = tControls.game and tModel.files[tControls.game.index].path;
    local sCategory, sTab = tContext.category, tContext.tab;
    -- Only general Options visits share navigation history. Direct shortcuts leave it untouched.
    local bRemember = pGame and not sCategory and tContext.resume ~= false;
    if (bRemember) then
        sCategory = INIFile.GetValue(pGame, "SETTINGS", "OptionsCategory");
        sTab = INIFile.GetValue(pGame, "SETTINGS", "OptionsTab");
    end
    local nInitial = tPageIndices[sCategory] or tPageIndices.General;
    local oInitial = tBooks[sCategory];
    if (oInitial and sTab and sTab ~= "") then
        for nTab = 0, oInitial:GetPageCount() - 1 do
            if (oInitial:GetPageText(nTab) == sTab) then oInitial:SetSelection(nTab); break; end
        end
    end

    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.saveNavigation
    @desc Saves only the last visited section and tab, independently of pending edits.
    @vis private
    !]]
    local function saveNavigation()
        if (not bRemember or FS.Game.Info ~= pGame) then return; end
        local sPage = oCategories:GetStringSelection();
        local oBook = tBooks[sPage];
        local sPageTab = oBook and oBook:GetPageText(oBook:GetSelection()) or "";
        local tNavigation = require("Windows.Editors.Common").model({{name = "Options navigation", path = pGame, kind = "ini"}});
        tNavigation.files[1].text = metadata(tNavigation.files[1].original, {
            {"OptionsCategory", sPage}, {"OptionsTab", sPageTab},
        });
        tNavigation.save();
    end

    select(nInitial);
    oLayout:Add(oBody, 1, wx.wxEXPAND);
    local oStatus = wx.wxStaticText(dDialog, wx.wxID_ANY, ""); oStatus:Hide(); oStatus:SetForegroundColour(wx.wxColour(170, 25, 25));
    oLayout:Add(oStatus, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL); oButtons:AddStretchSpacer();
    for _, tButton in ipairs({{wx.wxID_OK, "OK"}, {wx.wxID_APPLY, "Apply"}, {wx.wxID_CANCEL, "Cancel"}}) do
        local oButton = wx.wxButton(dDialog, tButton[1], tButton[2]); oButtons:Add(oButton, 0, wx.wxALL, 6);
    end
    oLayout:Add(oButtons, 0, wx.wxEXPAND + wx.wxALL, 6);
    dDialog:SetSizer(oLayout); dDialog:Layout(); center(dDialog, dParent);
    --[[!
    @fqxn CFS.Windows.Options.Private.onShow
    @desc Refreshes the selected page and native picker buttons when the Options dialog first becomes visible.
    @param any oEvent Native show event.
    @vis private
    !]]
    dDialog:Connect(wx.wxEVT_SHOW, function(oEvent)
        if (oEvent:IsShown()) then
            select(oCategories:GetSelection() + 1);
        end

        oEvent:Skip();
    end);
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.apply
    @desc Validates metadata, stages matching documentation renames, persists settings, and notifies the caller of accepted changes.
    @vis private
    !]]
    local function apply()
        local tKeyDraft = {};
        for sContext, tBindings in pairs(tKeyControls) do
            tKeyDraft[sContext] = {};
            for sAction, oControl in pairs(tBindings) do tKeyDraft[sContext][sAction] = oControl:GetValue():match("^%s*(.-)%s*$"); end
        end
        CFS.Keybinds.Validate(tKeyDraft);

        for _, sKey in ipairs({"game", "card"}) do
            local tInfo = tControls[sKey];
            if (tInfo) then
                local sName = tInfo.name:GetValue():match("^%s*(.-)%s*$");
                assert(sName ~= "" and not sName:find("[\r\n]"), "Enter a nonempty, single-line "..sKey.." name.");
                local tValues = {{"Name", sName}};
                if (sKey == "game") then
                    tValues[#tValues + 1] = {"DocsTheme", tInfo.docsTheme:GetStringSelection()};
                    tValues[#tValues + 1] = {"DocsPrismTheme", tInfo.docsPrism:GetStringSelection()};
                    tValues[#tValues + 1] = {"DocsIncludeStudio", tInfo.docsStudio:GetValue() and "true" or "false"};
                    tValues[#tValues + 1] = {"IncludePlugins", tInfo.docsPlugins:GetValue() and "true" or "false"};
                end
                if (sKey == "card") then
                    assert(tContext.cardSet and FS.CardSet.Info == tModel.files[tInfo.index].path, "The active card set changed. Reopen Options.");
                    for _, tColor in ipairs(tCardColors) do
                        tValues[#tValues + 1] = {tColor.setting, tControls[tColor.key]:GetColour():GetAsString(wx.wxC2S_HTML_SYNTAX)};
                    end
                    tValues[#tValues + 1] = {"PrintOverlayMeasurements", showMeasurements() and "1" or "0"};
                    local tUnits = selectedUnits();
                    for _, sUnit in ipairs(tUnitNames) do
                        tValues[#tValues + 1] = {"PrintOverlay"..sUnit, tUnits[sUnit] and "1" or "0"};
                    end
                    for _, sLayer in ipairs(tLayerNames) do
                        tValues[#tValues + 1] = {"PrintOverlay"..sLayer, tControls.printLayers[sLayer]:GetValue() and "1" or "0"};
                    end
                    tValues[#tValues + 1] = {"PrintOverlayProfile", sPrintProfile};
                    tValues[#tValues + 1] = {"PrintOverlayEnabled", tControls.printEnabled:GetValue() and "1" or "0"};
                    tValues[#tValues + 1] = {"PrintOverlayOpacity", tostring(tControls.printOpacity:GetValue())};
                    for _, tDimension in ipairs({{"CardWidth", tInfo.width}, {"CardHeight", tInfo.height}}) do
                        local nValue = tonumber(tDimension[2]:GetValue());
                        assert(nValue and nValue > 0 and nValue < math.huge and nValue == math.floor(nValue), "Card dimensions must be positive whole numbers.");
                        tValues[#tValues + 1] = {tDimension[1], tostring(nValue)};
                    end
                end
                tModel.files[tInfo.index].text = metadata(tModel.files[tInfo.index].original, tValues);
            end
        end
        -- Stage namespace changes alongside names so rollback covers both metadata and scripts.
        if (tContext.game and type(tContext.game) ~= "boolean") then
            local tGameInfo = tControls.game;
            local tSetInfo  = tControls.card;
            local sOldGame = INIFile.GetValue(tModel.files[tGameInfo.index].path, "SETTINGS", "Name");
            local sOldSet = tSetInfo and INIFile.GetValue(tModel.files[tSetInfo.index].path, "SETTINGS", "Name");

            require("Documentation").Stage(tModel, tContext.game.GetUUID(), sOldGame,
                tGameInfo.name:GetValue():match("^%s*(.-)%s*$"), tSetInfo and FS.CardSet.Info,
                sOldSet, tSetInfo and tSetInfo.name:GetValue():match("^%s*(.-)%s*$"));
        end

        tModel.save();
        if (tControls.card and tContext.state) then
            tContext.state.backgroundColor = FS.CardSet.GetBackgroundColor(FS.CardSet.Info, "ForgeBackgroundColor");
        end
        CFS.Keybinds.Apply(tKeyDraft);
        local bAutomatic = tControls.csv:GetValue();
        INIFile.SetValue(FS.AppCFG, "Settings", "ExternalCSVChanges", bAutomatic and "automatic" or "prompt");
        INIFile.SetValue(FS.AppCFG, "Settings", "LoadLastGame", tControls.loadLastGame:GetValue() and "1" or "0");
        INIFile.SetValue(FS.AppCFG, "Settings", "LoadLastCardSet", tControls.loadLastCardSet:GetValue() and "1" or "0");
        INIFile.SetValue(FS.AppCFG, "ManualEditor", "LineNumbers", tControls.manualLineNumbers:GetValue() and "1" or "0");
        WindowState.setRaiseTogether(tControls.raise:GetValue());
        if (tContext.state and tContext.cardSet) then
            for sKey, sSetting in pairs({overlay = "UtilityOverlay", horizontalCenter = "HorizontalCenterline", verticalCenter = "VerticalCenterline"}) do
                local bValue = tControls[sKey]:GetValue();
                INIFile.SetValue(FS.AppCFG, "Settings", sSetting, bValue and "1" or "0"); tContext.state[sKey] = bValue;
            end
        end
        for _, tColor in ipairs(tForgeColors) do
            local sColor = tControls[tColor.key]:GetColour():GetAsString(wx.wxC2S_HTML_SYNTAX);

            INIFile.SetValue(FS.AppCFG, "Settings", tColor.setting, sColor);
            if (tContext.state) then tContext.state[tColor.key] = sColor; end
        end

        local tGridColors = {};

        for _, tDefinition in ipairs(GridStyle.definitions) do
            tGridColors[tDefinition.key] = tControls.gridColors[tDefinition.key]:GetColour():GetAsString(wx.wxC2S_HTML_SYNTAX);
        end

        INIFile.SetValue(FS.AppCFG, "Grids", "DoubleClickTextEditing", tControls.doubleClickTextEditing:GetSelection() == 1 and "caret" or "selectAll");
        if (bMemoryKnown) then
            INIFile.SetValue(FS.AppCFG, "Settings", "TextCacheMB", tostring(oTextCacheBudget:GetValue() * 128));
            TextEffects.SetCacheBudget(oTextCacheBudget:GetValue() * nStepBytes);
        end
        GridStyle.save(tGridColors);
        local nCurrentBytes, nCurrentEntries = TextEffects.GetCacheUsage();
        local sCurrentMemory = bMemoryKnown and string.format("Available system memory when opened: %.2f GB", nFreeBytes / 1000000000) or "Available system memory could not be determined; budget editing is unavailable.";
        oTextCacheInfo:SetLabel(sCurrentMemory..string.format("\nEstimated retained cache: %.3f GB (%d results)", nCurrentBytes / 1000000000, nCurrentEntries));
        oTextCacheInfo:Wrap(450);

        if (tContext.changed) then tContext.changed(bAutomatic, tControls.game and tControls.game.name:GetValue():match("^%s*(.-)%s*$")); end
        CFS.Log.Note("Options saved.");
        oStatus:Hide(); dDialog:Layout();
        return true;
    end
    --[[!
    @fqxn CFS.Windows.Options.Private.Functions.protectedApply
    @desc Applies changes and displays failures without closing; closes only after successful application when requested.
    @param any bClose Close.
    @vis private
    !]]
    local function protectedApply(bClose)
        local bOK, sError = pcall(apply);
        if (bOK) then
            if (bClose) then dDialog:EndModal(wx.wxID_OK); end
        else
            oStatus:SetLabel(tostring(sError)); oStatus:Wrap(640); oStatus:Show(); dDialog:Layout();
            require("Errors").report(sError);
        end
    end
    dDialog:Connect(wx.wxID_APPLY, wx.wxEVT_COMMAND_BUTTON_CLICKED, function() protectedApply(false); end);
    dDialog:Connect(wx.wxID_OK, wx.wxEVT_COMMAND_BUTTON_CLICKED, function() protectedApply(true); end);
    return {dialog = dDialog, saveNavigation = saveNavigation, categories = oCategories, pages = tPages, controls = tControls, model = tModel, apply = apply, select = select, previewGridColors = previewGridColors};
end

--[[!
@fqxn CFS.Windows.Options.Functions.show
@pulsarlua function Options.show
@desc Runs the main Options dialog and destroys it after closing.
@param any dParent Parent window.
@param any tContext Context.
!]]
function Options.show(dParent, tContext)
    local tWindow = Options.create(dParent, tContext);
    local oState = WindowState.bind(tWindow.dialog, "Options");
    tWindow.dialog:ShowModal();
    local bSaved, sError = pcall(tWindow.saveNavigation);
    oState.close();
    tWindow.dialog:Destroy();
    if (not bSaved) then require("Errors").report(sError); end
end

return Options;
