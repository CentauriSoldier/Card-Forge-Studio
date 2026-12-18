--[[!
@fqxn CFS.Windows.Editors.Common
@desc
<section aria-label="Editors.Common overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">Editors.Common</h2><p style="font-size:1.15rem;margin:0">The shared editor helper supplies consistent drafts and save protections.</p></div>
<h3>How it fits into your work</h3><p>Game and card-set editors gather drafts, validate them, and stage writes with external-edit checks.</p>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.GameEditor">GameEditor</a></h3><p style="margin:0">Game Editor organizes the shared scripts used throughout a game.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.CardSetEditor">CardSetEditor</a></h3><p style="margin:0">Card Set Editor brings the active set's scripts and notes together.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.EditorSettings">EditorSettings</a></h3><p style="margin:0">Shared settings keep the code editors consistent across projects.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.Documentation">Documentation</a></h3><p style="margin:0">This helper keeps generated documentation names aligned when a game or card set is renamed.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">The common helper handles files; individual editors decide which files and controls to present.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual methods, inputs, and results.</p>
</section>
!]]

-- Shared source draft, saving, and editor controls for the two source windows.
local wx = require("wx");

-- Keyboard bindings are defined in CFS.Keybinds, under Script Editor.


local wxstc = wxstc;
local EditorSettings = require("Windows.EditorSettings");
local WindowState = require("Windows.WindowState");
local Common = {};

--[[!
@fqxn CFS.Windows.Editors.Common.Private.Functions.read
@desc Reads the complete source file in binary mode and checks read and close success.
@vis private
@param any pFile File path.
!]]
local function read(pFile)
    local hFile = assert(io.open(pFile, "rb"));
    local sText = assert(hFile:read("a"));
    assert(hFile:close());
    return sText;
end
--[[!
@fqxn CFS.Windows.Editors.Common.Private.Functions.temporary
@desc Creates and closes a temporary file beside the target for staged source changes.
@vis private
@param any pFile File path.
@param any sSuffix Suffix.
!]]
local function temporary(pFile, sSuffix)
    local oFile = wx.wxFile();
    local pTemp = wx.wxFileName.CreateTempFileName(pFile..sSuffix, oFile);
    if (oFile:IsOpened()) then oFile:Close(); end
    oFile:delete();
    assert(pTemp ~= "", "Could not stage source changes.");
    return pTemp;
end
--[[!
@fqxn CFS.Windows.Editors.Common.Functions.model
@pulsarlua function Common.model
@desc Loads source records into an in-memory draft model with syntax checks and transactional saves.
@param any tFiles Source-file records.
!]]
function Common.model(tFiles)
    local tModel = {files = {}};
    for _, tFile in ipairs(tFiles) do
        local sText = read(tFile.path);
        tModel.files[#tModel.files + 1] = {path = tFile.path, name = tFile.name, kind = tFile.kind, group = tFile.group, original = sText, text = sText};
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Model.dirty
    @desc Reports whether any source draft differs from its original contents.
    @vis public
    !]]
    function tModel.dirty()
        for _, tFile in ipairs(tModel.files) do if (tFile.text ~= tFile.original) then return true; end end
        return false;
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Model.check
    @desc Compiles Lua drafts without executing them; returns the first syntax error or true.
    @vis public
    !]]
    function tModel.check()
        for _, tFile in ipairs(tModel.files) do
            if (tFile.kind == "lua") then
                local fChunk, sError = load(tFile.text:gsub("^\239\187\191", ""), "@"..tFile.path, "t", {});
                if (not fChunk) then return false, sError; end
            end
        end
        return true;
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Model.save
    @desc Checks syntax and external changes, stages modified files with recovery copies, and restores attempted replacements on failure.
    @param function|nil fBeforeReplace Publishes the verified card recovery record before either replacement.
    @vis public
    !]]
    function tModel.save(fBeforeReplace)
        local bValid, sError = tModel.check(); assert(bValid, sError);
        local tPending = {};
        local bOK, sFailure = xpcall(function()
            for _, tFile in ipairs(tModel.files) do
                if (tFile.text ~= tFile.original) then
                    assert(read(tFile.path) == tFile.original, tFile.name.." changed externally. Close and reopen the editor before saving.");
                    local tSave = {file = tFile};
                    tPending[#tPending + 1] = tSave;
                    tSave.stage = temporary(tFile.path, ".source-draft-");
                    local hFile = assert(io.open(tSave.stage, "wb"));
                    local bWrite, sWriteError = hFile:write(tFile.text);
                    local bClose, sCloseError = hFile:close();
                    assert(bWrite, sWriteError); assert(bClose, sCloseError);
                    assert(read(tSave.stage) == tFile.text, "Incomplete staged write for "..tFile.name..".");
                    tSave.recovery = temporary(tFile.path, ".source-recovery-");
                    assert(wx.wxCopyFile(tFile.path, tSave.recovery, true), "Could not preserve "..tFile.name..".");
                    assert(read(tSave.recovery) == tFile.original, "Incomplete recovery copy for "..tFile.name..".");
                end
            end
            if (fBeforeReplace) then fBeforeReplace(); end
            for _, tSave in ipairs(tPending) do
                assert(read(tSave.file.path) == tSave.file.original, tSave.file.name.." changed while saving.");
            end
            for _, tSave in ipairs(tPending) do
                tSave.attempted = true;
                assert(wx.wxRenameFile(tSave.stage, tSave.file.path, true), "Could not replace "..tSave.file.name..".");
                tSave.replaced = true;
            end
        end, debug.traceback);
        local tRecoveryErrors = {};
        if (not bOK) then
            for _, tSave in ipairs(tPending) do
                if (tSave.attempted and tSave.recovery and (not fBeforeReplace or tSave.replaced)) then
                    local bRestored = pcall(function()
                        assert(read(tSave.recovery) == tSave.file.original);
                        if (fBeforeReplace) then
                            assert(read(tSave.file.path) == tSave.file.text);
                            assert(wx.wxRenameFile(tSave.recovery, tSave.file.path, true));
                        else
                            assert(wx.wxCopyFile(tSave.recovery, tSave.file.path, true));
                        end
                        assert(read(tSave.file.path) == tSave.file.original);
                    end);
                    if (not bRestored) then
                        tSave.retain = true;
                        tRecoveryErrors[#tRecoveryErrors + 1] = "Original retained at "..tSave.recovery;
                    end
                end
            end
        end
        for _, tSave in ipairs(tPending) do
            if (tSave.stage and wx.wxFileExists(tSave.stage)) then wx.wxRemoveFile(tSave.stage); end
            if (tSave.recovery and not tSave.retain and wx.wxFileExists(tSave.recovery)) then wx.wxRemoveFile(tSave.recovery); end
        end
        assert(bOK, tostring(sFailure)..(#tRecoveryErrors > 0 and "\n"..table.concat(tRecoveryErrors, "\n") or ""));
        for _, tSave in ipairs(tPending) do tSave.file.original = tSave.file.text; end
        return true;
    end

    --[[!
    @fqxn CFS.Windows.Editors.Common.Model.restore
    @desc Restores an explicitly requested missing file from its retained draft. Stages bytes beside the destination and never overwrites a file that has reappeared.
    @param number nIndex File index.
    !]]
    function tModel.restore(nIndex)
        local tFile = assert(tModel.files[nIndex], "Unknown source file.");
        assert(tFile.missing, "Source file is not marked missing.");
        assert(not wx.wxFileExists(tFile.path) and not wx.wxDirExists(tFile.path), "The file has reappeared; it was not overwritten. Refresh the file list before saving.");
        if (tFile.kind == "lua") then
            local fChunk, sError = load(tFile.text:gsub("^\239\187\191", ""), "@"..tFile.path, "t", {});
            assert(fChunk, sError);
        end
        local pStage = temporary(tFile.path, ".source-restore-");
        local bOK, sError = pcall(function()
            local hFile = assert(io.open(pStage, "wb"));
            local bWritten, sWriteError = hFile:write(tFile.text);
            local bClosed, sCloseError = hFile:close();
            assert(bWritten, sWriteError); assert(bClosed, sCloseError);
            assert(read(pStage) == tFile.text, "Incomplete staged restore for "..tFile.name..".");
            assert(wx.wxRenameFile(pStage, tFile.path, false), "Could not restore "..tFile.name..". The destination was not overwritten.");
        end);
        if (not bOK) then
            if (wx.wxFileExists(pStage)) then wx.wxRemoveFile(pStage); end
            error(sError, 0);
        end
        tFile.original = tFile.text; tFile.missing = false;
    end
    return tModel;
end
--[[!
@fqxn CFS.Windows.Editors.Common.Functions.create
@pulsarlua function Common.create
@desc Creates a source editor with shared preferences, file tabs, validation, protected saving, and optional persistent navigation.
@param any dParent Parent window.
@param any tFiles Source-file records.
@param any sTitle Display title.
@param any tOptions Options table.
!]]
function Common.create(dParent, tFiles, sTitle, tOptions)
    tOptions = tOptions or {};
    local tModel = Common.model(tFiles);
    local dFrame = wx.wxFrame(dParent, wx.wxID_ANY, sTitle or "Source Editor", wx.wxDefaultPosition, wx.wxSize(1000, 750));
    dFrame:SetMinSize(wx.wxSize(650, 450));
    local sState = tOptions.windowState or "SourceEditor";
    WindowState.register(sState, {savePosition = true, saveSize = true, saveVisible = false});
    local oState = WindowState.bind(dFrame, sState, tOptions.stateFile);
    local dPanel = wx.wxPanel(dFrame, wx.wxID_ANY);
    local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    local tBooks, tBarIndicators = {}, {};
    for nIndex = 1, #(tOptions.groups or {"Source"}) do
        tBooks[nIndex] = tOptions.groups and wxaui.wxAuiNotebook(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize,
            wxaui.wxAUI_NB_TOP + wxaui.wxAUI_NB_SCROLL_BUTTONS + (tOptions.liveFiles and wxaui.wxAUI_NB_CLOSE_ON_ACTIVE_TAB or 0)) or wx.wxNotebook(dPanel, wx.wxID_ANY);
        if (tOptions.groups) then tBooks[nIndex]:SetArtProvider(wxaui.wxAuiDefaultTabArt()); end
    end
    local dBook = tBooks[1];
    local tEditors, tFileEditors, tPages = {}, {}, {};
    local dEditingArea = tOptions.groups and wx.wxPanel(dPanel, wx.wxID_ANY) or nil;
    local oEditingLayout = dEditingArea and wx.wxBoxSizer(wx.wxVERTICAL) or nil;
    local nActiveFile;
    local bRefreshingFiles = false;
    local bResolvingFiles = false;
    local tDismissedFiles = {};
    local tListedFiles = tFiles;
    local oMissingBitmap = wx.wxArtProvider.GetBitmap(wx.wxART_ERROR, wx.wxART_OTHER, wx.wxSize(14, 14));
    local openFile;
    local tNewButtons = {};
    if (dEditingArea) then dEditingArea:SetSizer(oEditingLayout); end
    local oStatus = wx.wxStaticText(dPanel, wx.wxID_ANY, "");
    local oSave = wx.wxButton(dPanel, wx.wxID_SAVE, "Save");
    local oClose = wx.wxButton(dPanel, wx.wxID_CLOSE, "Close");
    local oTimer = wx.wxTimer(dFrame, wx.wxNewId());
    local bClosed = false;
    local tFindBar = EditorSettings.findBar(dPanel, function()
        local nIndex = tOptions.groups and nActiveFile or (tBooks[1]:GetSelection() + 1);
        return nIndex and tFileEditors[nIndex];
    end);
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.pull
    @desc Copies text from instantiated editor controls into their source drafts.
    @vis private
    !]]
    local function pull()
        for nIndex, oCode in pairs(tFileEditors) do tModel.files[nIndex].text = oCode:GetText(); end
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.refresh
    @desc Synchronizes drafts, syntax status, dirty tab labels, Save enablement, and the frame title.
    @vis private
    !]]
    local function refresh()
        pull();
        local bValid, sError = tModel.check();
        local bMissing = false;
        for _, tFile in ipairs(tModel.files) do bMissing = bMissing or tFile.missing == true; end
        oStatus:SetLabel(not bValid and sError or bMissing and "Missing files are retained for recovery. Save restores them; closing offers Save, Discard, or Cancel." or "");
        oStatus:Show(not bValid or bMissing);
        oSave:Enable(bValid and (tModel.dirty() or bMissing));
        for nIndex, tFile in ipairs(tModel.files) do
            local tPage = tPages[nIndex];
            tPage.book:SetPageText(tPage.index, tFile.name..(tFile.missing and " [missing]" or "")..(tFile.text ~= tFile.original and " *" or ""));
            if (tOptions.groups) then tPage.book:SetPageBitmap(tPage.index, tFile.missing and oMissingBitmap or wx.wxNullBitmap); end
        end
        local sFile = nActiveFile and (" - "..tOptions.groups[tModel.files[nActiveFile].group].." / "..tModel.files[nActiveFile].name) or "";
        dFrame:SetTitle((sTitle or "Source Editor")..sFile..(tModel.dirty() and " *" or ""));
        dPanel:Layout();
        return bValid;
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.protect
    @desc Wraps an editor action so failures are logged and displayed in the status area.
    @vis private
    @param any fAction Action.
    !]]
    local function protect(fAction)
        return function(...)
            local tArgs = table.pack(...);
            local bOK, sError = xpcall(function() return fAction(table.unpack(tArgs, 1, tArgs.n)); end, debug.traceback);
            if (not bOK) then
                oStatus:SetLabel(tostring(sError)); oStatus:Show(true); dPanel:Layout();
                require("Errors").report(sError);
            end
        end;
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.createCode
    @desc Creates an editor for one draft and connects delayed validation after text changes.
    @vis private
    @param any nIndex Index.
    @param any dParent Parent window.
    !]]
    local function createCode(nIndex, dParent)
        local tFile = tModel.files[nIndex];
        local oCode = wxstc.wxStyledTextCtrl(dParent, wx.wxID_ANY);
        EditorSettings.configure(oCode, tFile.kind, tFindBar.focus);
        if (tFile.kind == "lua") then require("Autocomplete").Attach(oCode, not tOptions.completion and (tFile.path or ""):find("RowProc", 1, true) ~= nil, tOptions.completion); end
        oCode:SetText(tFile.text); oCode:EmptyUndoBuffer();
        oCode:Connect(wxstc.wxEVT_STC_CHANGE, function() oTimer:StartOnce(250); end);
        tEditors[#tEditors + 1] = oCode; tFileEditors[nIndex] = oCode;
        return oCode;
    end
    for nIndex, tFile in ipairs(tModel.files) do
        local oBook = assert(tBooks[tFile.group or 1], "Unknown source group.");
        local dPage = tOptions.groups and wx.wxPanel(oBook, wx.wxID_ANY) or createCode(nIndex, oBook);
        tPages[nIndex] = {book = oBook, index = oBook:GetPageCount(), panel = dPage};
        oBook:AddPage(dPage, tFile.name);
    end
    local oBar, oTheme, oFontSize, unregister = EditorSettings.bar(dPanel, tEditors, tFindBar, tOptions.completion);
    oLayout:Add(oBar, 0, wx.wxEXPAND + wx.wxALL, 8);
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.ensurePage
    @desc Activates the selected group, lazily creates its editor, and updates group indicators and editor visibility.
    @vis private
    @param any oBook Book.
    !]]
    local function ensurePage(oBook)
        if (bRefreshingFiles) then return; end
        for _, oOther in ipairs(tBooks) do
            tBarIndicators[oOther]:SetBackgroundColour(wx.wxColour(oOther == oBook and "#4598D5" or "#173451"));
            tBarIndicators[oOther]:Refresh();
            oOther:GetArtProvider():SetColour(wx.wxColour("#D8D8D8"));
            oOther:GetArtProvider():SetActiveColour(wx.wxColour(oOther == oBook and "#A6CEF0" or "#D8D8D8"));
            oOther:Refresh();
        end
        local nSelection = oBook:GetSelection();
        for nIndex, tPage in ipairs(tPages) do
            if (tPage.book == oBook and tPage.index == nSelection) then
                if (not tFileEditors[nIndex]) then
                    local oCode = createCode(nIndex, dEditingArea);
                    oEditingLayout:Add(oCode, 1, wx.wxEXPAND);
                    EditorSettings.apply(oCode);
                end
                for nFile, oCode in pairs(tFileEditors) do oCode:Show(nFile == nIndex); end
                nActiveFile = nIndex; dEditingArea:Layout(); refresh();
                break;
            end
        end
    end
    for nIndex, oBook in ipairs(tBooks) do
        if (tOptions.groups) then
            local oIndicator = wx.wxPanel(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(5, 34));
            tBarIndicators[oBook] = oIndicator;
            oBook:SetTabCtrlHeight(30);
            local nHeight = 34;
            oBook:SetMinSize(wx.wxSize(-1, nHeight)); oBook:SetMaxSize(wx.wxSize(-1, nHeight));
            oBook:Connect(wxaui.wxEVT_COMMAND_AUINOTEBOOK_PAGE_CHANGED, protect(function(oEvent) ensurePage(oBook); oEvent:Skip(); end));
            --[[!
            @fqxn CFS.Windows.Editors.Common.Private.Functions.activate
            @desc Activates the clicked source group and propagates the mouse event.
            @vis private
            @param any oEvent Event.
            !]]
            local function activate(oEvent) ensurePage(oBook); oEvent:Skip(); end
            oBook:Connect(wx.wxEVT_LEFT_UP, protect(activate));
            local oNode = oBook:GetChildren():GetFirst();
            while (oNode) do
                local oChild = oNode:GetData();
                if (oChild:GetClassInfo():GetClassName() == "wxAuiTabCtrl") then oChild:DynamicCast("wxWindow"):Connect(wx.wxEVT_LEFT_UP, protect(activate)); end
                oNode = oNode:GetNext();
            end
        end
        if (tOptions.groups) then
            local oTabRow = wx.wxBoxSizer(wx.wxHORIZONTAL);
            oTabRow:Add(tBarIndicators[oBook], 0, wx.wxEXPAND + wx.wxRIGHT, 3);
            if (tOptions.newBitmap) then
                local oLabel = wx.wxStaticText(dPanel, wx.wxID_ANY, tOptions.groups[nIndex], wx.wxDefaultPosition, wx.wxSize(78, -1));
                oTabRow:Add(oLabel, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 5);
            end
            oTabRow:Add(oBook, 1, wx.wxEXPAND);
            if (tOptions.newFile) then
                local oNew;
                if (tOptions.newBitmap) then
                    oNew = wx.wxBitmapButton(dPanel, wx.wxID_ANY, tOptions.newBitmap, wx.wxDefaultPosition, wx.wxSize(30, 30));
                    local sHint = "New script in "..tOptions.groups[nIndex];
                    oNew:SetName(sHint);
                    oNew:SetToolTip(sHint);
                else
                    oNew = wx.wxButton(dPanel, wx.wxID_ANY, "New...");
                end
                tNewButtons[nIndex] = oNew;
                oTabRow:Add(oNew, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 6);
                oNew:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(function()
                    local tFile = tOptions.newFile(dFrame, nIndex);
                    if (tFile) then openFile(tFile); end
                end));
            end
            oLayout:Add(oTabRow, 0, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 8);
        else
            oLayout:Add(oBook, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 8);
        end
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.openFile
    @desc Selects an open file or creates a missing file without overwriting, then appends and activates its tab.
    @vis private
    @param any tFile File.
    !]]
    openFile = function(tFile)
        tDismissedFiles[tFile.path] = nil;
        local oBook = assert(tBooks[tFile.group], "Unknown source group.");
        for nIndex, tExisting in ipairs(tModel.files) do
            if (tExisting.path:gsub("\\", "/"):lower() == tFile.path:gsub("\\", "/"):lower()) then
                oBook:SetSelection(tPages[nIndex].index); ensurePage(oBook); return nIndex;
            end
        end
        if (not wx.wxFileExists(tFile.path)) then
            local oFile = wx.wxFile(); local bCreated = oFile:Create(tFile.path, false);
            if (bCreated) then oFile:Close(); end; oFile:delete();
            assert(bCreated, "Could not create source file. Existing files are never overwritten.");
        end
        local nIndex = #tModel.files + 1;
        tModel.files[nIndex] = Common.model({tFile}).files[1];
        local dPage = wx.wxPanel(oBook, wx.wxID_ANY);
        tPages[nIndex] = {book = oBook, index = oBook:GetPageCount(), panel = dPage};
        oBook:AddPage(dPage, tFile.name); oBook:SetSelection(tPages[nIndex].index); ensurePage(oBook);
        return nIndex;
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.refreshFiles
    @desc Reconciles grouped file tabs without replacing surviving editor controls or drafts. The recovery preference controls retention of deleted files. All new files are read before changing the UI.
    @param table tFiles Current ordered source-file records.
    !]]
    local function refreshFiles(tFiles)
        if (bResolvingFiles) then return false; end
        if (bClosed) then return; end
        tListedFiles = tFiles;
        assert(tOptions.groups, "Live file reconciliation requires grouped source tabs.");
        pull();
        local function key(pFile)
            local sPath = io.normalizepath(pFile):gsub("\\", "/");
            return package.config:sub(1, 1) == "\\" and sPath:lower() or sPath;
        end
        local tExisting, tSelected = {}, {};
        local tActive = nActiveFile and tModel.files[nActiveFile];
        for nIndex, tFile in ipairs(tModel.files) do
            local tPage = tPages[nIndex];
            tExisting[key(tFile.path)] = {file = tFile, page = tPage, editor = tFileEditors[nIndex]};
            if (tPage.book:GetSelection() == tPage.index) then tSelected[tPage.book] = tFile; end
        end
        local tNext, tSeen = {}, {};
        for _, tFile in ipairs(tFiles) do
            assert(tBooks[tFile.group], "Unknown source group.");
            local sKey = key(tFile.path);
            assert(not tSeen[sKey], "Duplicate source file: "..tFile.path);
            tSeen[sKey] = true;
            if (not tDismissedFiles[tFile.path]) then
                local tEntry = tExisting[sKey] or {file = Common.model({tFile}).files[1]};
                tNext[#tNext + 1] = {entry = tEntry, source = tFile, missing = false};
            end
        end
        for _, tFile in ipairs(tModel.files) do
            if (not tSeen[key(tFile.path)] and not tDismissedFiles[tFile.path] and EditorSettings.get().keepDeletedFiles) then
                tNext[#tNext + 1] = {entry = tExisting[key(tFile.path)], missing = true};
            end
        end
        for pFile in pairs(tDismissedFiles) do
            if (not tSeen[key(pFile)]) then tDismissedFiles[pFile] = nil; end
        end
        local bChanged = #tNext ~= #tModel.files;
        for nIndex, tItem in ipairs(tNext) do
            if (tItem.entry.file ~= tModel.files[nIndex] or (tItem.entry.file.missing == true) ~= tItem.missing) then bChanged = true; end
            if (tItem.source and (tItem.source.name ~= tItem.entry.file.name or tItem.source.path ~= tItem.entry.file.path)) then bChanged = true; end
        end
        if (not bChanged) then return; end

        bRefreshingFiles = true;
        dFrame:Freeze();
        local bOK, sError = xpcall(function()
            for _, oBook in ipairs(tBooks) do
                while (oBook:GetPageCount() > 0) do assert(oBook:RemovePage(0), "Could not detach source tab."); end
            end
            local tKeep = {};
            for _, tItem in ipairs(tNext) do tKeep[tItem.entry.file] = true; end
            for _, tEntry in pairs(tExisting) do
                if (not tKeep[tEntry.file]) then
                    if (tEntry.editor) then
                        oEditingLayout:Detach(tEntry.editor);
                        for nIndex = #tEditors, 1, -1 do
                            if (tEditors[nIndex] == tEntry.editor) then table.remove(tEditors, nIndex); end
                        end
                        tEntry.editor:Destroy();
                    end
                    tEntry.page.panel:Destroy();
                end
            end
            tModel.files = {};
            for nIndex in pairs(tFileEditors) do tFileEditors[nIndex] = nil; end
            tPages = {}; nActiveFile = nil;
            for nIndex, tItem in ipairs(tNext) do
                local tEntry, tFile = tItem.entry, tItem.entry.file;
                if (tItem.source) then tFile.name = tItem.source.name; tFile.path = tItem.source.path; end
                tFile.missing = tItem.missing;
                tModel.files[nIndex] = tFile;
                tFileEditors[nIndex] = tEntry.editor;
                local oBook = tBooks[tFile.group];
                local dPage = tEntry.page and tEntry.page.panel or wx.wxPanel(oBook, wx.wxID_ANY);
                tPages[nIndex] = {book = oBook, index = oBook:GetPageCount(), panel = dPage};
                oBook:AddPage(dPage, tFile.name);
                if (tFile == tActive) then nActiveFile = nIndex; end
            end
            for nIndex, tFile in ipairs(tModel.files) do
                local tPage = tPages[nIndex];
                if (tSelected[tPage.book] == tFile) then tPage.book:SetSelection(tPage.index); end
            end
            if (not nActiveFile) then nActiveFile = #tModel.files > 0 and 1 or nil; end
            if (nActiveFile) then
                local tPage = tPages[nActiveFile]; tPage.book:SetSelection(tPage.index);
            end
        end, debug.traceback);
        bRefreshingFiles = false; dFrame:Thaw();
        if (not bOK) then error(sError, 0); end
        if (nActiveFile) then ensurePage(tPages[nActiveFile].book); else refresh(); end
        dFrame:Layout();
    end
    if (dEditingArea) then
        oLayout:Add(dEditingArea, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT, 8);
        ensurePage(tOptions.newBitmap and tPages[1] and tPages[1].book or tBooks[1]);
    end
    oStatus:SetForegroundColour(wx.wxColour(170, 25, 25));
    oLayout:Add(oStatus, 0, wx.wxEXPAND + wx.wxALL, 8);
    local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
    oButtons:AddStretchSpacer(); oButtons:Add(oSave, 0, wx.wxALL, 4); oButtons:Add(oClose, 0, wx.wxALL, 4);
    oLayout:Add(oButtons, 0, wx.wxEXPAND + wx.wxALL, 4);
    dPanel:SetSizer(oLayout);
    local oFrameLayout = wx.wxBoxSizer(wx.wxVERTICAL);
    oFrameLayout:Add(dPanel, 1, wx.wxEXPAND); dFrame:SetSizer(oFrameLayout);
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.save
    @desc Pulls drafts, applies save-time preferences, saves the source transaction, and refreshes dirty indicators.
    @vis private
    !]]
    local function save()
        pull();
        for nIndex, tFile in ipairs(tModel.files) do
            tFile.text = tFileEditors[nIndex] and EditorSettings.cleanControl(tFileEditors[nIndex]) or EditorSettings.prepareSave(tFile.text);
        end
        local bValid, sError = tModel.check(); assert(bValid, sError);
        for nIndex, tFile in ipairs(tModel.files) do
            if (tFile.missing) then tModel.restore(nIndex); end
        end
        tModel.save(); refresh();
        CFS.Log.Note(tOptions.savedMessage or "Card-set source saved. Live file monitoring will apply the changes.");
    end
    -- Resolve one tab before removing its retained draft. Folder reconciliation
    -- pauses during modal prompts so indices and editor controls remain stable.
    local function closeFile(nIndex)
        if (bResolvingFiles) then return false; end
        bResolvingFiles = true;
        local bOK, bClose = pcall(function()
            pull();
            local tFile = assert(tModel.files[nIndex], "Unknown source file.");
            if (not wx.wxFileExists(tFile.path)) then tFile.missing = true; end
            if ((tFile.missing and EditorSettings.get().keepDeletedFiles) or (not tFile.missing and tFile.text ~= tFile.original)) then
                local nAnswer;
                if (tFile.missing) then
                    nAnswer = tOptions.confirmMissing and tOptions.confirmMissing(tFile) or wx.wxMessageBox(tFile.name.." no longer exists on disk. Save the retained contents to restore it? No discards this tab.", "Missing source file", wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_WARNING, dFrame);
                else
                    nAnswer = tOptions.confirm and tOptions.confirm() or wx.wxMessageBox("Save changes to "..tFile.name.."? No discards this tab.", "Source Editor", wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION, dFrame);
                end
                if (nAnswer ~= wx.wxYES and nAnswer ~= wx.wxNO) then return false; end
                if (nAnswer == wx.wxYES) then
                    if (tFile.missing) then tModel.restore(nIndex); else
                        local tSingle = Common.model({}); tSingle.files = {tFile}; tSingle.save();
                    end
                end
            end
            tDismissedFiles[tFile.path] = true;
            return true;
        end);
        bResolvingFiles = false;
        if (not bOK) then error(bClose, 0); end
        if (bClose) then refreshFiles(tOptions.listFiles and tOptions.listFiles() or tListedFiles); else refresh(); end
        return bClose;
    end
    if (tOptions.liveFiles) then
        for _, oBook in ipairs(tBooks) do
            oBook:Connect(wxaui.wxEVT_COMMAND_AUINOTEBOOK_PAGE_CLOSE, protect(function(oEvent)
                oEvent:Veto();
                for nIndex, tPage in ipairs(tPages) do
                    if (tPage.book == oBook and tPage.index == oEvent:GetSelection()) then closeFile(nIndex); break; end
                end
            end));
        end
    end
    --[[!
    @fqxn CFS.Windows.Editors.Common.Private.Functions.allowClose
    @desc Asks whether unsaved drafts should be saved, discarded, or kept open.
    @vis private
    !]]
    local function allowClose()
        pull();
        if (tOptions.liveFiles) then
            for nIndex = #tModel.files, 1, -1 do
                if (tModel.files[nIndex].missing or not wx.wxFileExists(tModel.files[nIndex].path)) then
                    if (not closeFile(nIndex)) then return false; end
                end
            end
        end
        if (not tModel.dirty()) then return true; end
        bResolvingFiles = true;
        local bOK, nAnswer = pcall(function()
            return tOptions.confirm and tOptions.confirm() or wx.wxMessageBox("Save your source changes? No discards the draft.", "Source Editor", wx.wxYES_NO + wx.wxCANCEL + wx.wxICON_QUESTION, dFrame);
        end);
        bResolvingFiles = false;
        if (not bOK) then error(nAnswer, 0); end
        if (nAnswer == wx.wxYES) then save(); return true; end
        return nAnswer == wx.wxNO;
    end
    oSave:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, protect(save));
    dFrame:Connect(wx.wxEVT_CHAR_HOOK, protect(function(oEvent)
        if (CFS.Keybinds.Matches("Script Editor", "Save", oEvent)) then save();
        else oEvent:Skip(); end
    end));
    oClose:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() dFrame:Close(); end);
    dFrame:Connect(oTimer:GetId(), wx.wxEVT_TIMER, protect(refresh));
    dFrame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
        if (bResolvingFiles) then oEvent:Veto(); return; end
        local bOK, bContinue = pcall(allowClose);
        if (not bOK or not bContinue) then
            if (oEvent:CanVeto()) then oEvent:Veto(); end
            if (not bOK) then require("Errors").report(bContinue); oStatus:SetLabel(tostring(bContinue)); oStatus:Show(true); dPanel:Layout(); end
            return;
        end
        if (tOptions.navigationFile and #tModel.files > 0) then
            local nFile = nActiveFile or (dBook:GetSelection() + 1);
            local tFile = tModel.files[nFile];
            local bSaved, sError = pcall(function()
                local tNavigation = Common.model({{path = tOptions.navigationFile, name = "Editor navigation", kind = "ini"}});
                local sText = tNavigation.files[1].original;
                local sNewline = sText:find("\r\n", 1, true) and "\r\n" or "\n";
                local tLines, bSection, bWritten = {}, false, false;
                --[[!
                @fqxn CFS.Windows.Editors.Common.Private.Functions.append
                @desc Adds the active-file key to the navigation INI section once.
                @vis private
                !]]
                local function append()
                    if (bSection and not bWritten) then tLines[#tLines + 1] = "ActiveFile="..tostring(tFile.group or 1)..":"..tFile.name; bWritten = true; end
                end
                for sLine in (sText:gsub("\r\n", "\n").."\n"):gmatch("(.-)\n") do
                    local sSection = sLine:match("^%s*%[([^%]]+)%]%s*$");
                    if (sSection) then append(); bSection = sSection:lower() == "editor.navigation"; end
                    if (bSection and sLine:match("^%s*[Aa][Cc][Tt][Ii][Vv][Ee][Ff][Ii][Ll][Ee]%s*=")) then
                        sLine = "ActiveFile="..tostring(tFile.group or 1)..":"..tFile.name; bWritten = true;
                    end
                    tLines[#tLines + 1] = sLine;
                end
                append();
                if (not bWritten) then tLines[#tLines + 1] = "[Editor.Navigation]"; bSection = true; append(); end
                tNavigation.files[1].text = table.concat(tLines, sNewline); tNavigation.save();
            end);
            if (not bSaved) then require("Errors").report(sError); if (oEvent:CanVeto()) then oEvent:Veto(); end; return; end
        end
        bClosed = true; oTimer:Stop(); unregister(); oState.close();
        if (tOptions.onClose) then tOptions.onClose(); end
        oEvent:Skip();
    end);
    if (tOptions.navigationFile) then
        local sActive = INIFile.GetValue(tOptions.navigationFile, "Editor.Navigation", "ActiveFile");
        for nIndex, tFile in ipairs(tModel.files) do
            if (sActive == tostring(tFile.group or 1)..":"..tFile.name) then
                local tPage = tPages[nIndex]; tPage.book:SetSelection(tPage.index);
                if (dEditingArea) then ensurePage(tPage.book); end
                break;
            end
        end
    end
    refresh(); dFrame:Show(true); dFrame:Layout();
    return {frame = dFrame, book = dBook, books = tBooks, barIndicators = tBarIndicators, newButtons = tNewButtons, openFile = openFile, refreshFiles = refreshFiles, editors = tEditors, fileEditors = tFileEditors, editingArea = dEditingArea, findBar = tFindBar, model = tModel, theme = oTheme, fontSize = oFontSize, refresh = refresh, save = save,
        --[[!
        @fqxn CFS.Windows.Editors.Common.Private.Functions.close
        @desc Closes through unsaved-draft protection; returns immediately if already closed.
        @vis private
        !]]
        closeFile = closeFile,
        close = function() if (bClosed) then return true; end return dFrame:Close(); end,
        --[[!
        @fqxn CFS.Windows.Editors.Common.Private.Functions.show
        @desc Shows and raises the source editor frame.
        @vis private
        !]]
        show = function() dFrame:Show(true); dFrame:Raise(); end};
end
return Common;
