--[[!
@fqxn CFS.Windows.Columns
@desc
<section aria-label="Columns overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">Columns</h2><p style="font-size:1.15rem;margin:0">Column Management changes the source table structure with a focused interface.</p></div>
<h3>How it fits into your work</h3><p>Save outstanding changes before opening, then add, rename, or delete supported columns. Closing with changes saves them and reloads the set.</p>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.DataGrid">Data Grid</a></h3><p style="margin:0">The common grid supplies table controls for both data windows.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys">Processing System</a></h3><p style="margin:0">ProcSys keeps project files, card values, and the preview working together as you edit.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys.Save">Card Data Saving</a></h3><p style="margin:0">The save service protects the connection between edited card data and disk files.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys.CSV">Card Data Processing</a></h3><p style="margin:0">The CSV processor connects entered values with the values used to draw a card.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">Name remains required. Failed saves keep the dialog open. Closing unchanged does not trigger an unnecessary reload.</p></aside>
<h3>After renaming a column</h3><p>The table and its code-column definitions stay aligned, but references inside your own scripts are not automatically rewritten. If a drawing or processing script uses the old header name, update that reference too.</p>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual methods, inputs, and results.</p>
</section>
!]]

local wx      = require("wx");
local CSV     = require("ProcSys.CSV");
local Columns = {};


--[[!
@fqxn CFS.Windows.Columns.Functions.Show
@pulsarlua function Columns.Show
@desc Manages source headers, column types and detached settings drafts. Existing drafts must be saved first; closing saves changes, and failures leave the dialog open. Settings-only edits save metadata without rewriting Data.csv.
@param wxWindow dParent Parent window.
@param table tSession Shared Base and Final Data session.
@note Name values remain editable, but the required Name header is protected. Script references are not rewritten.
!]]
function Columns.Show(dParent, tSession)
    if (tSession.editing) then error("Finish code editing before managing columns.", 2); end

    if (tSession.dirty) then
        local dPrompt = wx.wxMessageDialog(dParent, "There are unsaved changes. Save them before managing columns?", "Columns", wx.wxOK + wx.wxCANCEL + wx.wxICON_QUESTION);

        dPrompt:SetOKCancelLabels("Save", "Cancel");
        local nAnswer = dPrompt:ShowModal();

        dPrompt:Destroy();
        if (nAnswer ~= wx.wxID_OK) then return; end
        tSession.save();
    end

    local tColumnTypes, sColumnsOriginal = tSession.options.onGetColumnTypes();
    local tTypeNames = {};
    for sType in pairs(CSV.COLUMN_TYPE) do tTypeNames[#tTypeNames + 1] = sType; end
    table.sort(tTypeNames);

    local dDialog = wx.wxDialog(dParent, wx.wxID_ANY, "Columns", wx.wxDefaultPosition, wx.wxSize(820, 800), wx.wxDEFAULT_DIALOG_STYLE + wx.wxRESIZE_BORDER);
    local oLayout = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oLeft   = wx.wxBoxSizer(wx.wxVERTICAL);
    local oRight  = wx.wxBoxSizer(wx.wxVERTICAL);
    local oList   = wx.wxListBox(dDialog, wx.wxID_ANY);
    local oName   = wx.wxTextCtrl(dDialog, wx.wxID_ANY, "");
    local oType   = wx.wxChoice(dDialog, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tTypeNames);
    local oActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local tButtons = {};
    local bChanged = false;
    local bTypesChanged = false;
    local bLoading = false;
    local oSettings = wx.wxPanel(dDialog, wx.wxID_ANY);
    local oSettingsLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    local oRequired = wx.wxCheckBox(oSettings, wx.wxID_ANY, "Error on empty");
    local oEmptyColor = wx.wxColourPickerCtrl(oSettings, wx.wxID_ANY, wx.wxColour("#E6E6E6"));
    local oOff = wx.wxTextCtrl(oSettings, wx.wxID_ANY, "false");
    local oOn = wx.wxTextCtrl(oSettings, wx.wxID_ANY, "true");
    local oNumber = wx.wxChoice(oSettings, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, {"INTEGER", "FLOAT"});
    local oChoices = wx.wxListBox(oSettings, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(-1, 90));
    local oChoiceText = wx.wxTextCtrl(oSettings, wx.wxID_ANY, "");
    local oChoiceActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local tChoiceButtons = {};
    local oHelp = wx.wxStaticText(oSettings, wx.wxID_ANY, "");

    local function fIconButton(oParent, nID, sIcon, sAction, sDescription)
        local pIcons = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."../../Images/Controls/";
        local oBitmap = wx.wxBitmap(pIcons..sIcon..".png", wx.wxBITMAP_TYPE_PNG);
        local oDisabled = wx.wxBitmap(pIcons..sIcon.."Disabled.png", wx.wxBITMAP_TYPE_PNG);
        assert(oBitmap:IsOk() and oDisabled:IsOk(), "Cannot load control icon: "..sIcon);
        local oButton = wx.wxBitmapButton(oParent, nID, oBitmap);
        oButton:SetBitmapDisabled(oDisabled);
        oButton:SetLabel(sAction); oButton:SetName(sAction); oButton:SetToolTip(sAction..": "..sDescription);
        return oButton;
    end

    local tSettingGroups = {
        {"Empty values (all except TEXT / CODE)", {{"", oRequired}, {"Empty background color", oEmptyColor}}},
        {"Binary values (TOGGLE / CHECKLIST)", {{"Off / unchecked value", oOff}, {"On / checked value", oOn}}},
        {"Number format (SPINNER)", {{"Number type", oNumber}}},
        {"Choices (DROPDOWN / MULTISELECT)", {{"Choices", oChoices}, {"Choice text", oChoiceText}}},
    };
    local tLabels = {};
    local nLabelWidth = 0;
    for _, tGroup in ipairs(tSettingGroups) do
        local oGroup = wx.wxStaticBoxSizer(wx.wxVERTICAL, oSettings, tGroup[1]);
        local oRows = wx.wxFlexGridSizer(0, 2, 6, 8);
        oRows:AddGrowableCol(1, 1);
        for _, tField in ipairs(tGroup[2]) do
            local oLabel = wx.wxStaticText(oSettings, wx.wxID_ANY, tField[1]);
            tLabels[#tLabels + 1] = oLabel;
            nLabelWidth = math.max(nLabelWidth, oLabel:GetBestSize():GetWidth());
            oRows:Add(oLabel, 0, wx.wxALIGN_CENTER_VERTICAL);
            oRows:Add(tField[2], 1, wx.wxEXPAND);
        end
        oGroup:Add(oRows, 0, wx.wxEXPAND + wx.wxALL, 6);
        if (tGroup[2][1][2] == oChoices) then oGroup:Add(oChoiceActions, 0, wx.wxALIGN_RIGHT); end
        oSettingsLayout:Add(oGroup, 0, wx.wxEXPAND + wx.wxBOTTOM, 8);
    end
    for _, oLabel in ipairs(tLabels) do oLabel:SetMinSize(wx.wxSize(nLabelWidth, -1)); end
    for _, tAction in ipairs({
        {"Add choice", "New", "Add the entered text to the choices."},
        {"Replace choice", "Rename", "Replace the selected choice with the entered text."},
        {"Remove choice", "Delete", "Remove the selected choice."},
    }) do
        local sAction = tAction[1];
        local oButton = fIconButton(oSettings, wx.wxID_ANY, tAction[2], sAction, tAction[3]);
        tChoiceButtons[sAction] = oButton;
        oChoiceActions:Add(oButton, 0, wx.wxALL, 4);
    end
    oSettingsLayout:Add(oHelp, 0, wx.wxEXPAND + wx.wxALL, 4);
    oSettings:SetSizer(oSettingsLayout);

    oList:SetMinSize(wx.wxSize(220, -1));
    oName:SetToolTip("Column name: enter a name to add or rename a column.");
    oLeft:Add(oList, 1, wx.wxEXPAND + wx.wxALL, 12);
    oLeft:Add(oName, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 12);
    oRight:Add(wx.wxStaticText(dDialog, wx.wxID_ANY, "Column type"), 0, wx.wxLEFT + wx.wxRIGHT + wx.wxTOP, 12);
    oRight:Add(oType, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxTOP, 12);
    local oTypeHelp = wx.wxStaticText(dDialog, wx.wxID_ANY, "Changing a type leaves existing cell values unchanged.");
    oTypeHelp:Wrap(440);
    oRight:Add(oTypeHelp, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxTOP, 12);
    oRight:Add(oSettings, 0, wx.wxEXPAND + wx.wxALL, 8);

    for _, tAction in ipairs({
        {"Add", "New", "Add a column using the entered name."},
        {"Rename", "Rename", "Rename the selected column using the entered name."},
        {"Delete", "Delete", "Delete the selected column and its data after confirmation."},
    }) do
        local sLabel = tAction[1];
        local oButton = fIconButton(dDialog, wx.wxID_ANY, tAction[2], sLabel, tAction[3]);

        tButtons[sLabel] = oButton;
        oActions:Add(oButton, 0, wx.wxALL, 6);
    end
    oLeft:Add(oActions, 0, wx.wxALIGN_CENTER + wx.wxALL, 6);
    oRight:AddStretchSpacer();
    local oCloseHelp = wx.wxStaticText(dDialog, wx.wxID_ANY, "Name is required. Update renamed column references in your scripts manually. Changes save when this window closes.");
    oCloseHelp:Wrap(440);
    oRight:Add(oCloseHelp, 0, wx.wxEXPAND + wx.wxALL, 12);
    local oWindowActions = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oSave = fIconButton(dDialog, wx.wxID_OK, "Save", "Save and close", "Save column changes and settings, then close this window.");
    local oDiscard = fIconButton(dDialog, wx.wxID_ANY, "Discard", "Discard settings and close", "Discard settings drafts and close. Column additions, renames and deletions remain in Base Data.");
    oWindowActions:Add(oSave, 0, wx.wxALL, 6);
    oWindowActions:Add(oDiscard, 0, wx.wxALL, 6);
    oRight:Add(oWindowActions, 0, wx.wxALIGN_RIGHT + wx.wxALL, 6);
    oLayout:Add(oLeft, 1, wx.wxEXPAND);
    oLayout:Add(oRight, 2, wx.wxEXPAND);
    dDialog:SetSizer(oLayout);
    dDialog:SetMinSize(oLayout:GetMinSize());
    dDialog:CentreOnParent();

    -- Declare local helpers together so their definitions remain alphabetical.
    local close;
    local refresh;
    local run;
    local fSettings;


    --[[!
    @fqxn CFS.Windows.Columns.Private.Functions.close
    @desc Saves and reloads the set only after structural changes; failed saves keep the dialog open.
    @vis private
    !]]
    close = function()
        run(function()
            if (bChanged or bTypesChanged) then
                CSV.syncColumns(tSession.headers, tColumnTypes);
                local _, sCurrent = tSession.options.onGetColumnTypes();
                assert(sCurrent == sColumnsOriginal, "Column metadata changed while this window was open. Reopen Columns before changing types.");
            end
            if (bChanged) then
                tSession.save();
                local _, sCurrent = tSession.options.onGetColumnTypes();
                sColumnsOriginal = sCurrent;
            end
            if (bTypesChanged) then
                sColumnsOriginal = tSession.options.onSaveColumnTypes(tColumnTypes, sColumnsOriginal);
            end
            if (bChanged) then
                tSession.options.onReloadStructure();
            end
            dDialog:EndModal(wx.wxID_OK);
        end);
    end


    --[[!
    @fqxn CFS.Windows.Columns.Private.Functions.refresh
    @desc Repopulates column headers and updates available column actions.
    @vis private
    !]]
    refresh = function()
        oList:Clear();

        for _, sHeader in ipairs(tSession.headers) do
            oList:Append(sHeader);
        end
        tButtons.Rename:Enable(false);
        tButtons.Delete:Enable(false);
        oType:SetSelection(wx.wxNOT_FOUND);
        oType:Enable(false);
        oSettings:Enable(false);
    end

    --[[!
    @fqxn CFS.Windows.Columns.Private.Functions.fSettings
    @desc Displays the selected detached settings record; inactive type settings are retained.
    !]]
    fSettings = function()
        local tColumn = tColumnTypes[oList:GetStringSelection()];
        if (not tColumn) then return; end
        bLoading = true;
        local sType = tColumn.Type;
        local bCustom = sType ~= "TEXT" and sType ~= "CODE";
        local bBinary = sType == "TOGGLE" or sType == "CHECKLIST";
        local bChoices = sType == "DROPDOWN" or sType == "MULTISELECT";
        oSettings:Enable(bCustom);
        oRequired:SetValue(tColumn.ErrorOnEmpty);
        oEmptyColor:SetColour(wx.wxColour(tColumn.EmptyColor));
        oOff:ChangeValue(tColumn.Off); oOn:ChangeValue(tColumn.On);
        oOff:Enable(bBinary); oOn:Enable(bBinary);
        oNumber:SetStringSelection(tColumn.NumberType); oNumber:Enable(sType == "SPINNER");
        oChoices:Clear();
        for _, sChoice in ipairs(tColumn.Choices) do oChoices:Append(sChoice); end
        oChoices:Enable(bChoices); oChoiceText:Enable(bChoices);
        for _, oButton in pairs(tChoiceButtons) do oButton:Enable(bChoices); end
        local tHelp = {
            TOGGLE = "Blank is ghosted. Right-click clears/restores off; left-click toggles populated cells.",
            CHECKLIST = "A single checkbox. Off/on values must be distinct and nonempty.",
            COLOR = "Cell format: R,G,B,A — four integers from 0 to 255. The popup includes Clear.",
            IMAGE = "Paths are relative to the active resource folder, as in drawing scripts.",
            MULTILINE = "Click a cell to edit its full text in a popup; Clear leaves it blank.",
            MULTISELECT = 'Cell format: {"Flying", "Fast"}. Clear leaves the source cell blank.',
            SPINNER = "Blank is distinct from zero. No value is inserted until you apply an edit.",
            DROPDOWN = "The blank entry clears the source cell.",
        };
        oHelp:SetLabel(tHelp[sType] or "No custom settings for this type.");
        oHelp:Wrap(440);
        bLoading = false;
        dDialog:Layout();
    end


    --[[!
    @fqxn CFS.Windows.Columns.Private.Functions.run
    @desc Executes a column-management action and reports failures without dismissing the dialog.
    @param any fAction Action.
    @vis private
    !]]
    run = function(fAction)
        local bOK, sError = xpcall(fAction, debug.traceback);

        if (not bOK) then
            require("Errors").report(sError);
        end
    end

    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function()
        local sHeader = oList:GetStringSelection();
        local bEditable = sHeader ~= "" and sHeader:upper() ~= "NAME";

        oName:SetValue(sHeader);
        tButtons.Rename:Enable(bEditable);
        tButtons.Delete:Enable(bEditable);
        oType:Enable(sHeader ~= "");
        if (sHeader ~= "") then oType:SetStringSelection(tColumnTypes[sHeader].Type); fSettings(); end
    end);

    oType:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function()
        local sHeader = oList:GetStringSelection();
        if (sHeader == "") then return; end
        local sType = oType:GetStringSelection();
        if (tColumnTypes[sHeader].Type ~= sType) then
            tColumnTypes[sHeader].Type = sType;
            bTypesChanged = true;
            fSettings();
        end
    end);

    for _, tField in ipairs({{oOff, "Off"}, {oOn, "On"}}) do
        local oControl, sKey = tField[1], tField[2];
        oControl:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED, function()
            if (bLoading) then return; end
            local tColumn = tColumnTypes[oList:GetStringSelection()];
            if (tColumn) then tColumn[sKey] = oControl:GetValue(); bTypesChanged = true; end
        end);
    end
    oRequired:Connect(wx.wxEVT_COMMAND_CHECKBOX_CLICKED, function()
        if (bLoading) then return; end
        local tColumn = tColumnTypes[oList:GetStringSelection()];
        if (tColumn) then tColumn.ErrorOnEmpty = oRequired:GetValue(); bTypesChanged = true; end
    end);
    oNumber:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function()
        if (bLoading) then return; end
        local tColumn = tColumnTypes[oList:GetStringSelection()];
        if (tColumn) then tColumn.NumberType = oNumber:GetStringSelection(); bTypesChanged = true; end
    end);
    oEmptyColor:Connect(wx.wxEVT_COMMAND_COLOURPICKER_CHANGED, function()
        if (bLoading) then return; end
        local tColumn = tColumnTypes[oList:GetStringSelection()];
        if (tColumn) then
            local oColor = oEmptyColor:GetColour();
            tColumn.EmptyColor = string.format("#%02X%02X%02X", oColor:Red(), oColor:Green(), oColor:Blue());
            bTypesChanged = true;
        end
    end);
    oChoices:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED, function() oChoiceText:ChangeValue(oChoices:GetStringSelection()); end);
    for sAction, oButton in pairs(tChoiceButtons) do
        oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            run(function()
                local tColumn = tColumnTypes[oList:GetStringSelection()];
                if (not tColumn) then return; end
                local nIndex, sChoice = oChoices:GetSelection() + 1, oChoiceText:GetValue();
                if (sAction ~= "Add choice") then assert(nIndex > 0, "Select a choice first."); end
                if (sAction == "Remove choice") then table.remove(tColumn.Choices, nIndex);
                else
                    assert(sChoice ~= "", "Blank is reserved for clearing the cell.");
                    for nOther, sOther in ipairs(tColumn.Choices) do
                        assert(sOther ~= sChoice or (sAction == "Replace choice" and nOther == nIndex), "Choices must be distinct.");
                    end
                    tColumn.Choices[sAction == "Add choice" and #tColumn.Choices + 1 or nIndex] = sChoice;
                end
                bTypesChanged = true; fSettings();
            end);
        end);
    end
    oDiscard:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        if (bChanged) then
            wx.wxMessageBox("Settings drafts will be discarded. Unsaved column additions, renames, or deletions remain in Base Data; save or reload them there.", "Columns", wx.wxOK + wx.wxICON_INFORMATION, dDialog);
        end
        dDialog:EndModal(wx.wxID_CANCEL);
    end);

    for _, sAction in ipairs({"Add", "Rename", "Delete"}) do
        local sOperation = sAction;

        tButtons[sAction]:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
            run(function()
                local sHeader = oList:GetStringSelection();
                local sNew    = oName:GetValue():match("^%s*(.-)%s*$");

                if (sOperation == "Delete" and wx.wxMessageBox("Delete column '"..sHeader.."' and all its data?", "Delete Column", wx.wxYES_NO + wx.wxICON_WARNING, dDialog) ~= wx.wxYES) then
                    return;
                end
                tSession.changeColumn(sOperation:lower(), sOperation == "Add" and sNew or sHeader, sNew);
                if (sOperation == "Add") then
                    tColumnTypes[sNew] = CSV.syncColumns({sNew}, {})[sNew];
                elseif (sOperation == "Rename" and sNew ~= sHeader) then
                    tColumnTypes[sNew] = tColumnTypes[sHeader];
                    tColumnTypes[sHeader] = nil;
                elseif (sOperation == "Delete") then
                    tColumnTypes[sHeader] = nil;
                end
                bChanged = true;
                refresh();
            end);
        end);
    end

    dDialog:Connect(wx.wxID_OK, wx.wxEVT_COMMAND_BUTTON_CLICKED, close);
    dDialog:Connect(wx.wxID_CANCEL, wx.wxEVT_COMMAND_BUTTON_CLICKED, close);
    dDialog:Connect(wx.wxEVT_CLOSE_WINDOW, close);
    refresh();
    dDialog:ShowModal();
    dDialog:Destroy();
end


return Columns;
