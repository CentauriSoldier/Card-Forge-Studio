--[[!
@fqxn CFS.Windows.EditorSettings
@desc
<section aria-label="EditorSettings overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">EditorSettings</h2><p style="font-size:1.15rem;margin:0">Shared settings keep the code editors consistent across projects.</p></div>
<h3>How it fits into your work</h3><p>Editors use the same palettes, controls, and save-time whitespace rules.</p>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.EditorOptions">EditorOptions</a></h3><p style="margin:0">Editor Options lets you tailor the editing experience where you work.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.GameEditor">GameEditor</a></h3><p style="margin:0">Game Editor organizes the shared scripts used throughout a game.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.CardSetEditor">CardSetEditor</a></h3><p style="margin:0">Card Set Editor brings the active set's scripts and notes together.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.CodeEditor">CodeEditor</a></h3><p style="margin:0">Code Editor is a focused editor for a code cell's stored script.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">Editor appearance and whitespace policies are separate from card text styles.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual methods, inputs, and results.</p>
</section>
!]]

-- Shared preferences and registered editor controls. Manual changes notify all editors.
local wx = require("wx");
local wxstc = wxstc;
local EditorSettings = {};
local _nWordIndicator = 8;
local _tScrollWidthDirty = setmetatable({}, {__mode = "k"});
local _aFontSizes = {8, 9, 10, 11, 12, 14, 16, 18, 20, 22, 24, 28, 32, 36,};
-- Background, text, comments, keywords, literals, strings, numbers, operators,
-- caret, selection, gutter text, current line.
local _tThemes = {
    {name = "Default", marginBackground = "#FFFFFF", marginForeground = "#555555", foldBackground = "#FFFFFF", foldForeground = "#555555", colors = {"#FFFFFF", "#000000", "#287832", "#2346B4", "#2346B4", "#963C28", "#000000", "#000000", "#000000", "#C0D8FF", "#555555", "#F5F5F5",},},
    {name = "Zenburn", marginBackground = "#454545", marginForeground = "#B8C8C8", foldBackground = "#494949", foldForeground = "#B8C8C8", colors = {"#3F3F3F", "#DCDCCC", "#7F9F7F", "#F0DFAF", "#DCA3A3", "#CC9393", "#8CD0D3", "#F0EFD0", "#DCDCCC", "#585858", "#9FAFAF", "#494949",},},
    {name = "Synthwave Protocol", matchBackground = "#A78BFA", marginBackground = "#100B27", marginForeground = "#3AA0FF", foldBackground = "#150F2E", foldForeground = "#3AA0FF", colors = {"#0B0620", "#D0D0F0", "#5F7A9A", "#00B7FF", "#FFF1A8", "#B98B6A", "#FF3B6A", "#FF3B6A", "#FF0000", "#6545A0", "#3AA0FF", "#140B34",},},
};

-- Adapted palettes; token mappings and readable gutters are specific to this editor.
-- Sources: github.com/dracula/dracula-theme, nordtheme/nord, morhetz/gruvbox,
-- catppuccin/catppuccin, rose-pine/palette, altercation/solarized, folke/tokyonight.nvim.
_tThemes[#_tThemes + 1] = {name = "Dracula", marginBackground = "#44475A", marginForeground = "#F8F8F2", foldBackground = "#44475A", foldForeground = "#6272A4", colors = {"#282A36", "#F8F8F2", "#6272A4", "#FF79C6", "#BD93F9", "#F1FA8C", "#BD93F9", "#F8F8F2", "#F8F8F2", "#44475A", "#6272A4", "#44475A",},};
_tThemes[#_tThemes + 1] = {name = "Alucard", marginBackground = "#CFCFDE", marginForeground = "#1F1F1F", foldBackground = "#CFCFDE", foldForeground = "#6C664B", colors = {"#FFFBEB", "#1F1F1F", "#6C664B", "#A3144D", "#644AC9", "#14710A", "#A34D14", "#036A96", "#1F1F1F", "#CFCFDE", "#6C664B", "#CFCFDE",},};
_tThemes[#_tThemes + 1] = {name = "Nord", marginBackground = "#3B4252", marginForeground = "#D8DEE9", foldBackground = "#3B4252", foldForeground = "#81A1C1", colors = {"#2E3440", "#D8DEE9", "#81A1C1", "#81A1C1", "#B48EAD", "#A3BE8C", "#B48EAD", "#88C0D0", "#D8DEE9", "#3B4252", "#81A1C1", "#3B4252",},};
_tThemes[#_tThemes + 1] = {name = "Gruvbox Dark", marginBackground = "#3C3836", marginForeground = "#EBDBB2", foldBackground = "#3C3836", foldForeground = "#928374", colors = {"#282828", "#EBDBB2", "#928374", "#FB4934", "#D3869B", "#B8BB26", "#D3869B", "#FE8019", "#EBDBB2", "#3C3836", "#928374", "#3C3836",},};
_tThemes[#_tThemes + 1] = {name = "Gruvbox Light", marginBackground = "#EBDBB2", marginForeground = "#3C3836", foldBackground = "#EBDBB2", foldForeground = "#928374", colors = {"#FBF1C7", "#3C3836", "#928374", "#9D0006", "#8F3F71", "#79740E", "#8F3F71", "#AF3A03", "#3C3836", "#EBDBB2", "#928374", "#EBDBB2",},};
_tThemes[#_tThemes + 1] = {name = "Catppuccin Mocha", marginBackground = "#313244", marginForeground = "#CDD6F4", foldBackground = "#313244", foldForeground = "#9399B2", colors = {"#1E1E2E", "#CDD6F4", "#9399B2", "#CBA6F7", "#FAB387", "#A6E3A1", "#FAB387", "#89DCEB", "#CDD6F4", "#313244", "#9399B2", "#313244",},};
_tThemes[#_tThemes + 1] = {name = "Catppuccin Macchiato", marginBackground = "#363A4F", marginForeground = "#CAD3F5", foldBackground = "#363A4F", foldForeground = "#939AB7", colors = {"#24273A", "#CAD3F5", "#939AB7", "#C6A0F6", "#F5A97F", "#A6DA95", "#F5A97F", "#8BD5CA", "#CAD3F5", "#363A4F", "#939AB7", "#363A4F",},};
_tThemes[#_tThemes + 1] = {name = "Catppuccin Frappe", marginBackground = "#414559", marginForeground = "#C6D0F5", foldBackground = "#414559", foldForeground = "#949CBB", colors = {"#303446", "#C6D0F5", "#949CBB", "#CA9EE6", "#EF9F76", "#A6D189", "#EF9F76", "#81C8BE", "#C6D0F5", "#414559", "#949CBB", "#414559",},};
_tThemes[#_tThemes + 1] = {name = "Catppuccin Latte", marginBackground = "#CCD0DA", marginForeground = "#4C4F69", foldBackground = "#CCD0DA", foldForeground = "#7C7F93", colors = {"#EFF1F5", "#4C4F69", "#7C7F93", "#8839EF", "#FE640B", "#40A02B", "#FE640B", "#179299", "#4C4F69", "#CCD0DA", "#7C7F93", "#CCD0DA",},};
_tThemes[#_tThemes + 1] = {name = "Rose Pine", marginBackground = "#26233A", marginForeground = "#E0DEF4", foldBackground = "#26233A", foldForeground = "#908CAA", colors = {"#191724", "#E0DEF4", "#908CAA", "#C4A7E7", "#EB6F92", "#F6C177", "#EBBCBA", "#9CCFD8", "#E0DEF4", "#26233A", "#908CAA", "#26233A",},};
_tThemes[#_tThemes + 1] = {name = "Rose Pine Moon", marginBackground = "#393552", marginForeground = "#E0DEF4", foldBackground = "#393552", foldForeground = "#908CAA", colors = {"#232136", "#E0DEF4", "#908CAA", "#C4A7E7", "#EB6F92", "#F6C177", "#EA9A97", "#9CCFD8", "#E0DEF4", "#393552", "#908CAA", "#393552",},};
_tThemes[#_tThemes + 1] = {name = "Rose Pine Dawn", marginBackground = "#F2E9E1", marginForeground = "#464261", foldBackground = "#F2E9E1", foldForeground = "#797593", colors = {"#FAF4ED", "#464261", "#797593", "#907AA9", "#B4637A", "#EA9D34", "#D7827E", "#286983", "#464261", "#F2E9E1", "#797593", "#F2E9E1",},};
_tThemes[#_tThemes + 1] = {name = "Solarized Dark", marginBackground = "#073642", marginForeground = "#839496", foldBackground = "#073642", foldForeground = "#657B83", colors = {"#002B36", "#839496", "#657B83", "#859900", "#CB4B16", "#2AA198", "#D33682", "#268BD2", "#839496", "#073642", "#657B83", "#073642",},};
_tThemes[#_tThemes + 1] = {name = "Solarized Light", marginBackground = "#EEE8D5", marginForeground = "#657B83", foldBackground = "#EEE8D5", foldForeground = "#839496", colors = {"#FDF6E3", "#657B83", "#839496", "#859900", "#CB4B16", "#2AA198", "#D33682", "#268BD2", "#657B83", "#EEE8D5", "#839496", "#EEE8D5",},};
_tThemes[#_tThemes + 1] = {name = "Tokyo Night", marginBackground = "#292E42", marginForeground = "#C0CAF5", foldBackground = "#292E42", foldForeground = "#737AA2", colors = {"#1A1B26", "#C0CAF5", "#737AA2", "#BB9AF7", "#FF9E64", "#9ECE6A", "#FF9E64", "#7DCFFF", "#C0CAF5", "#292E42", "#737AA2", "#292E42",},};
_tThemes[#_tThemes + 1] = {name = "Tokyo Night Storm", marginBackground = "#292E42", marginForeground = "#C0CAF5", foldBackground = "#292E42", foldForeground = "#737AA2", colors = {"#24283B", "#C0CAF5", "#737AA2", "#BB9AF7", "#FF9E64", "#9ECE6A", "#FF9E64", "#7DCFFF", "#C0CAF5", "#292E42", "#737AA2", "#292E42",},};
_tThemes[#_tThemes + 1] = {name = "Tokyo Night Moon", marginBackground = "#2F334D", marginForeground = "#C8D3F5", foldBackground = "#2F334D", foldForeground = "#828BB8", colors = {"#222436", "#C8D3F5", "#828BB8", "#C099FF", "#FF966C", "#C3E88D", "#FF966C", "#86E1FC", "#C8D3F5", "#2F334D", "#828BB8", "#2F334D",},};

--[[!
@fqxn CFS.Windows.EditorSettings.Functions.themes
@pulsarlua function EditorSettings.themes
@desc Returns the registered editor palettes, including token, gutter, and folding colors.
!]]
function EditorSettings.themes()
    return _tThemes;
end

local _tBindings = {
    {key = "findKey", modifiers = "findModifiers", label = "Find"},
    {key = "duplicateLineKey", modifiers = "duplicateLineModifiers", label = "Duplicate line"},
    {key = "moveLineUpKey", modifiers = "moveLineUpModifiers", label = "Move line up"},
    {key = "moveLineDownKey", modifiers = "moveLineDownModifiers", label = "Move line down"},
};

--[[!
@fqxn CFS.Windows.EditorSettings.Private.Functions.validBinding
@desc Checks supported key combinations while preserving existing Save and standard editing shortcuts.
@param number nKey Key code, or zero for an unassigned binding.
@param number nModifiers Ctrl, Shift, and Alt flags.
@ret boolean bValid Whether the combination is supported and unreserved.
@vis private
!]]
local function validBinding(nKey, nModifiers)
    if (nKey == 0) then return nModifiers == 0; end
    local bFunction = nKey >= wx.WXK_F1 and nKey <= wx.WXK_F12;
    local bCharacter = nKey >= 65 and nKey <= 90 or nKey >= 48 and nKey <= 57;
    local bArrow = nKey == wx.WXK_UP or nKey == wx.WXK_DOWN;
    if (not bFunction and not bCharacter and not bArrow) then return false; end
    if (not bFunction and (nModifiers & (wx.wxMOD_CONTROL | wx.wxMOD_ALT)) == 0) then return false; end
    -- Preserve Save, clipboard, select-all, undo/redo, and the native close shortcut.
    if (bCharacter and nModifiers == wx.wxMOD_CONTROL and ("ACSVXYZ"):find(string.char(nKey), 1, true)) then return false; end
    if (nKey == 90 and nModifiers == (wx.wxMOD_CONTROL | wx.wxMOD_SHIFT)) then return false; end
    if (nKey == wx.WXK_F4 and nModifiers == wx.wxMOD_ALT) then return false; end
    return true;
end

local _tDefinitions = {
    findKey = {setting = "FindKey", default = string.byte("F"), min = 0, max = wx.WXK_F12},
    findModifiers = {setting = "FindModifiers", default = wx.wxMOD_CONTROL, min = 0, max = 7},
    duplicateLineKey = {setting = "DuplicateLineKey", default = string.byte("D"), min = 0, max = wx.WXK_F12},
    duplicateLineModifiers = {setting = "DuplicateLineModifiers", default = wx.wxMOD_CONTROL | wx.wxMOD_SHIFT, min = 0, max = 7},
    moveLineUpKey = {setting = "MoveLineUpKey", default = wx.WXK_UP, min = 0, max = wx.WXK_F12},
    moveLineUpModifiers = {setting = "MoveLineUpModifiers", default = wx.wxMOD_CONTROL | wx.wxMOD_SHIFT, min = 0, max = 7},
    moveLineDownKey = {setting = "MoveLineDownKey", default = wx.WXK_DOWN, min = 0, max = wx.WXK_F12},
    moveLineDownModifiers = {setting = "MoveLineDownModifiers", default = wx.wxMOD_CONTROL | wx.wxMOD_SHIFT, min = 0, max = 7},
    autocompleteUseEditorFontSize = {setting = "AutocompleteUseEditorFontSize", default = true},
    referenceUseEditorFontSize = {setting = "ReferenceUseEditorFontSize", default = true},
    referenceListFontSize = {setting = "ReferenceListFontSize", default = 11, min = 8, max = 24},
    referenceDescriptionFontSize = {setting = "ReferenceDescriptionFontSize", default = 11, min = 8, max = 24},
    autocompleteUseEditorTheme = {setting = "AutocompleteUseEditorTheme", default = true},
    suggestionBackground = {setting = "SuggestionBackground", default = 1973806, min = 0, max = 16777215},
    suggestionText = {setting = "SuggestionText", default = 15263984, min = 0, max = 16777215},
    suggestionFontSize = {setting = "SuggestionFontSize", default = 11, min = 8, max = 24},
    documentationBackground = {setting = "DocumentationBackground", default = 16448245, min = 0, max = 16777215},
    documentationText = {setting = "DocumentationText", default = 1644830, min = 0, max = 16777215},
    documentationFontSize = {setting = "DocumentationFontSize", default = 11, min = 8, max = 24},
    hoverAliases = {setting = "HoverDocumentationAliases", default = true},
    hoverEnabled = {setting = "HoverDocumentationEnabled", default = true},
    hoverDelay = {setting = "HoverDocumentationDelay", default = 600, min = 100, max = 5000},
    autocompleteEnabled = {setting = "AutocompleteEnabled", default = true},
    autocompleteHelp = {setting = "AutocompleteHelp", default = true},
    autocompleteCharacters = {setting = "AutocompleteCharacters", default = 2, min = 1, max = 10},
    trimTrailing = {setting = "TrimTrailingWhitespace", default = false},
    finalNewline = {setting = "FinalNewline", default = false},
    autoCloseCodeColumnEditor = {setting = "AutoCloseCodeColumnEditor", default = true},
    keepDeletedFiles = {setting = "KeepDeletedFilesForRecovery", default = true},
    autoClose = {setting = "AutoClose", default = false},
    scrollPastEnd = {setting = "ScrollPastEnd", default = false},
    useTabs = {setting = "UseTabs", default = false},
    tabWidth = {setting = "TabWidth", default = 4, min = 1, max = 8},
    autoIndent = {setting = "AutoIndent", default = false},
    tabIndents = {setting = "TabIndents", default = true},
    backspaceUnindents = {setting = "BackspaceUnindents", default = false},
    wordWrap = {setting = "WordWrap", default = false},
    whitespace = {setting = "ShowWhitespace", default = false},
    lineEndings = {setting = "ShowLineEndings", default = false},
    indentGuides = {setting = "IndentGuides", default = false},
    lineNumbers = {setting = "LineNumbers", default = true},
    folding = {setting = "Folding", default = true},
    currentLine = {setting = "HighlightCurrentLine", default = true},
    columnGuide = {setting = "ColumnGuide", default = false},
    column = {setting = "GuideColumn", default = 80, min = 20, max = 240},
};
local _tCurrent;
local _tEditors = {};
--[[!
@fqxn CFS.Windows.EditorSettings.Private.Functions.current
@desc Loads validated editor preferences once, using built-in defaults for missing or unsupported values.
@vis private
!]]
local function current()
    if (_tCurrent) then return _tCurrent; end
    _tCurrent = {theme = 0, size = 11};
    local sTheme = INIFile.GetValue(FS.AppCFG, "CodeEditor", "Theme");
    for nIndex, tTheme in ipairs(_tThemes) do
        if (tTheme.name == sTheme) then _tCurrent.theme = nIndex - 1; end
    end
    local nSize = tonumber(INIFile.GetValue(FS.AppCFG, "CodeEditor", "FontSize"));
    for _, nValue in ipairs(_aFontSizes) do
        if (nValue == nSize) then _tCurrent.size = nSize; end
    end
    for sKey, tDefinition in pairs(_tDefinitions) do
        local sValue = INIFile.GetValue(FS.AppCFG, "CodeEditor", tDefinition.setting);
        local vValue = tDefinition.default;
        if (type(vValue) == "boolean") then
            if (sValue == "1" or sValue == "0") then vValue = sValue == "1"; end
        else
            local nValue = tonumber(sValue);
            if (nValue and nValue == math.floor(nValue) and nValue >= tDefinition.min and nValue <= tDefinition.max) then vValue = nValue; end
        end
        _tCurrent[sKey] = vValue;
    end
    for _, tBinding in ipairs(_tBindings) do
        if (not validBinding(_tCurrent[tBinding.key], _tCurrent[tBinding.modifiers])) then
            _tCurrent[tBinding.key] = _tDefinitions[tBinding.key].default;
            _tCurrent[tBinding.modifiers] = _tDefinitions[tBinding.modifiers].default;
        end
    end
    local tSeen, bConflict = {}, false;
    for _, tBinding in ipairs(_tBindings) do
        if (_tCurrent[tBinding.key] ~= 0) then
            local sChord = _tCurrent[tBinding.key]..":".._tCurrent[tBinding.modifiers];
            bConflict = bConflict or tSeen[sChord] == true;
            tSeen[sChord] = true;
        end
    end
    if (bConflict) then
        for _, tBinding in ipairs(_tBindings) do
            _tCurrent[tBinding.key] = _tDefinitions[tBinding.key].default;
            _tCurrent[tBinding.modifiers] = _tDefinitions[tBinding.modifiers].default;
        end
    end
    return _tCurrent;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.get
@pulsarlua function EditorSettings.get
@desc Returns a copy of current editor preferences.
!]]
function EditorSettings.get()
    local tCopy = {};
    for sKey, vValue in pairs(current()) do tCopy[sKey] = vValue; end
    return tCopy;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.bindings
@desc Returns the configurable editor command definitions.
@ret table tBindings Detached definitions with key, modifiers, and label fields.
!]]
function EditorSettings.bindings()
    local tCopy = {};
    for _, tBinding in ipairs(_tBindings) do
        tCopy[#tCopy + 1] = {key = tBinding.key, modifiers = tBinding.modifiers, label = tBinding.label};
    end
    return tCopy;
end

--[[!
@fqxn CFS.Windows.EditorSettings.Functions.bindingText
@desc Formats a supported key/modifier pair for the Bindings page.
@param number nKey Key code, or zero to disable the binding.
@param number nModifiers Modifier flags.
@ret string sText Human-readable shortcut.
!]]
function EditorSettings.bindingText(nKey, nModifiers)
    if (nKey == 0) then return "Unassigned"; end
    local tParts = {};
    if ((nModifiers & wx.wxMOD_CONTROL) ~= 0) then tParts[#tParts + 1] = "Ctrl"; end
    if ((nModifiers & wx.wxMOD_ALT) ~= 0) then tParts[#tParts + 1] = "Alt"; end
    if ((nModifiers & wx.wxMOD_SHIFT) ~= 0) then tParts[#tParts + 1] = "Shift"; end
    local tArrows = {[wx.WXK_UP] = "Up", [wx.WXK_DOWN] = "Down"};
    tParts[#tParts + 1] = tArrows[nKey] or (nKey >= wx.WXK_F1 and nKey <= wx.WXK_F12 and ("F"..tostring(math.floor(nKey - wx.WXK_F1 + 1))) or string.char(nKey));
    return table.concat(tParts, "+");
end

--[[!
@fqxn CFS.Windows.EditorSettings.Functions.sizes
@pulsarlua function EditorSettings.sizes
@desc Returns a copy of supported editor font sizes.
!]]
function EditorSettings.sizes()
    local tCopy = {};
    for nIndex, nSize in ipairs(_aFontSizes) do tCopy[nIndex] = nSize; end
    return tCopy;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Private.Functions.matchBrackets
@desc Highlights a matched or unmatched bracket at or immediately before the caret.
@vis private
@param any oCode Code.
!]]
local function matchBrackets(oCode)
    local nPosition, nBrace = oCode:GetCurrentPos(), -1;
    for _, nCandidate in ipairs({nPosition, nPosition - 1}) do
        if (nCandidate >= 0 and nCandidate < oCode:GetLength()) then
            local nChar = oCode:GetCharAt(nCandidate);
            if (nChar == 40 or nChar == 41 or nChar == 91 or nChar == 93 or nChar == 123 or nChar == 125 or nChar == 60 or nChar == 62) then
                nBrace = nCandidate; break;
            end
        end
    end
    local nMatch = nBrace >= 0 and oCode:BraceMatch(nBrace) or -1;
    if (nBrace < 0) then oCode:BraceHighlight(-1, -1);
    elseif (nMatch < 0) then oCode:BraceBadLight(nBrace);
    else oCode:BraceHighlight(nBrace, nMatch); end
    return nBrace, nMatch;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Private.Functions.updateScrollWidth
@desc Measures native line endpoints, including styled glyph widths and tab stops, to grow or shrink the horizontal range. Preserves the current horizontal position where content remains and clamps it when text fits. Word-wrapped editors have no horizontal range. Called after content/layout changes, not on every scroll event.
@param wxStyledTextCtrl oCode Editor whose content and layout are current.
@ret void none No values returned.
@vis private
!]]
local function updateScrollWidth(oCode)
    _tScrollWidthDirty[oCode] = nil;
    local nWidth = 1;
    if (oCode:GetWrapMode() == wxstc.wxSTC_WRAP_NONE) then
        for nLine = 0, oCode:GetLineCount() - 1 do
            local nStart = oCode:PositionFromLine(nLine);
            local nEnd = oCode:GetLineEndPosition(nLine);
            nWidth = math.max(nWidth, math.ceil(oCode:PointFromPosition(nEnd):GetX() - oCode:PointFromPosition(nStart):GetX()) + 1);
        end
    end

    local nAvailable = oCode:GetClientSize():GetWidth() - oCode:GetMarginLeft() - oCode:GetMarginRight();
    for nMargin = 0, 4 do nAvailable = nAvailable - oCode:GetMarginWidth(nMargin); end
    local nMaximum = math.max(0, nWidth - math.max(0, nAvailable));
    if (oCode:GetScrollWidth() ~= nWidth) then oCode:SetScrollWidth(nWidth); end
    if (oCode:GetXOffset() > nMaximum) then oCode:SetXOffset(nMaximum); end
end

--[[!
@fqxn CFS.Windows.EditorSettings.Functions.apply
@pulsarlua function EditorSettings.apply
@desc Applies current font, palette, margins, indentation, wrapping, and visibility preferences to an editor control.
@param any oCode Code.
!]]
function EditorSettings.apply(oCode)
        current();
        oCode:StyleSetFont(wxstc.wxSTC_STYLE_DEFAULT,
            wx.wxFont(_tCurrent.size, wx.wxFONTFAMILY_TELETYPE, wx.wxFONTSTYLE_NORMAL, wx.wxFONTWEIGHT_NORMAL));
        local tTheme = _tThemes[_tCurrent.theme + 1];
        local aColors = tTheme.colors;
        oCode:StyleSetBackground(wxstc.wxSTC_STYLE_DEFAULT, wx.wxColour(aColors[1]));
        oCode:StyleSetForeground(wxstc.wxSTC_STYLE_DEFAULT, wx.wxColour(aColors[2]));
        oCode:StyleClearAll();
        local tStyles = {
            {wxstc.wxSTC_LUA_COMMENT, 3,}, {wxstc.wxSTC_LUA_COMMENTLINE, 3,},
            {wxstc.wxSTC_LUA_COMMENTDOC, 3,}, {wxstc.wxSTC_LUA_WORD, 4,},
            {wxstc.wxSTC_LUA_WORD2, 5,}, {wxstc.wxSTC_LUA_STRING, 6,},
            {wxstc.wxSTC_LUA_CHARACTER, 6,}, {wxstc.wxSTC_LUA_LITERALSTRING, 6,},
            {wxstc.wxSTC_LUA_NUMBER, 7,}, {wxstc.wxSTC_LUA_OPERATOR, 8,},
            {wxstc.wxSTC_STYLE_LINENUMBER, 11,},
        };
        for _, tStyle in ipairs(tStyles) do
            oCode:StyleSetForeground(tStyle[1], wx.wxColour(aColors[tStyle[2]]));
        end
        oCode:StyleSetForeground(wxstc.wxSTC_STYLE_LINENUMBER, wx.wxColour(tTheme.marginForeground));
        oCode:StyleSetBackground(wxstc.wxSTC_STYLE_LINENUMBER, wx.wxColour(tTheme.marginBackground));
        oCode:SetFoldMarginColour(true, wx.wxColour(tTheme.foldBackground));
        oCode:SetFoldMarginHiColour(true, wx.wxColour(tTheme.foldBackground));
        for nMarker = wxstc.wxSTC_MARKNUM_FOLDEREND, wxstc.wxSTC_MARKNUM_FOLDEROPEN do
            oCode:MarkerSetForeground(nMarker, wx.wxColour(tTheme.foldForeground));
            oCode:MarkerSetBackground(nMarker, wx.wxColour(tTheme.foldBackground));
        end
        oCode:StyleSetForeground(wxstc.wxSTC_STYLE_BRACELIGHT, wx.wxColour(aColors[4]));
        oCode:StyleSetUnderline(wxstc.wxSTC_STYLE_BRACELIGHT, true);
        oCode:StyleSetBold(wxstc.wxSTC_STYLE_BRACELIGHT, true);
        oCode:StyleSetForeground(wxstc.wxSTC_STYLE_BRACEBAD, wx.wxColour("#E05C65"));
        oCode:StyleSetUnderline(wxstc.wxSTC_STYLE_BRACEBAD, true);
        oCode:SetCaretForeground(wx.wxColour(aColors[9]));
        oCode:SetSelBackground(true, wx.wxColour(aColors[10]));
        oCode:IndicatorSetStyle(_nWordIndicator, wxstc.wxSTC_INDIC_ROUNDBOX);
        oCode:IndicatorSetForeground(_nWordIndicator, wx.wxColour(tTheme.matchBackground or aColors[10]));
        oCode:IndicatorSetAlpha(_nWordIndicator, 100);
        oCode:IndicatorSetOutlineAlpha(_nWordIndicator, 180);
        oCode:IndicatorSetUnder(_nWordIndicator, true);
        oCode:SetCaretLineBackground(wx.wxColour(aColors[12]));
        oCode:SetCaretLineVisible(_tCurrent.currentLine);
        oCode:SetMarginWidth(0, _tCurrent.lineNumbers and (oCode:TextWidth(wxstc.wxSTC_STYLE_LINENUMBER, '9999') + 12) or 0);
        oCode:SetMarginWidth(1, _tCurrent.folding and oCode:GetLexer() == wxstc.wxSTC_LEX_LUA and 16 or 0);
        oCode:SetTabWidth(_tCurrent.tabWidth); oCode:SetIndent(_tCurrent.tabWidth); oCode:SetUseTabs(_tCurrent.useTabs);
        oCode:SetTabIndents(_tCurrent.tabIndents); oCode:SetBackSpaceUnIndents(_tCurrent.backspaceUnindents);
        oCode:SetWrapMode(_tCurrent.wordWrap and wxstc.wxSTC_WRAP_WORD or wxstc.wxSTC_WRAP_NONE);
        --Native tracking only grows; explicit measurement also shrinks after edits.
        oCode:SetScrollWidthTracking(false);
        oCode:SetViewWhiteSpace(_tCurrent.whitespace and wxstc.wxSTC_WS_VISIBLEALWAYS or wxstc.wxSTC_WS_INVISIBLE);
        oCode:SetMouseDwellTime(_tCurrent.hoverEnabled and _tCurrent.hoverDelay or wxstc.wxSTC_TIME_FOREVER);
        oCode:SetViewEOL(_tCurrent.lineEndings);
        oCode:SetEndAtLastLine(not _tCurrent.scrollPastEnd);
        oCode:SetIndentationGuides(_tCurrent.indentGuides and wxstc.wxSTC_IV_LOOKBOTH or wxstc.wxSTC_IV_NONE);
        oCode:SetEdgeMode(_tCurrent.columnGuide and wxstc.wxSTC_EDGE_LINE or wxstc.wxSTC_EDGE_NONE);
        oCode:SetEdgeColumn(_tCurrent.column); oCode:SetEdgeColour(wx.wxColour(tTheme.marginForeground));
        oCode:Colourise(0, -1);
        updateScrollWidth(oCode);
        matchBrackets(oCode);
        oCode:Refresh();
    end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.register
@pulsarlua function EditorSettings.register
@desc Registers controls for shared preference updates and returns an unregister callback.
@param any dWindow Window.
@param any tControls Controls.
@param table tFindBar Optional permanent Find bar to include in this row.
@param any fUpdated Updated.
!]]
function EditorSettings.register(dWindow, tControls, fUpdated)
    current();
    local tEntry = {window = dWindow, controls = tControls, update = fUpdated};
    _tEditors[tEntry] = true;
    --[[!
    @fqxn CFS.Windows.EditorSettings.Private.Functions.update
    @desc Applies current settings to registered controls and invokes the optional toolbar update callback.
    @vis private
    !]]
    local function update()
        for _, oCode in ipairs(tControls) do EditorSettings.apply(oCode); end
        if (fUpdated) then fUpdated(_tCurrent); end
    end
    tEntry.refresh = update;
    update();
    local bRegistered = true;
    --[[!
    @fqxn CFS.Windows.EditorSettings.Private.Functions.unregister
    @desc Removes this editor registration so destroyed controls stop receiving updates.
    @vis private
    !]]
    local function unregister()
        if (bRegistered) then _tEditors[tEntry] = nil; bRegistered = false; end
    end
    local nWindowID = dWindow:GetId();
    dWindow:Connect(wx.wxEVT_DESTROY, function(oEvent)
        if (oEvent:GetId() == nWindowID) then unregister(); end
        oEvent:Skip();
    end);
    return unregister;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.setMany
@pulsarlua function EditorSettings.setMany
@desc Validates all requested preferences before persisting them and refreshing registered editors.
@param any tValues Requested setting values.
!]]
function EditorSettings.setMany(tValues)
    current();
    for sKey, vValue in pairs(tValues) do
        local bValid = false;
        if (sKey == "theme") then bValid = type(vValue) == "number" and vValue == math.floor(vValue) and _tThemes[vValue + 1] ~= nil;
        elseif (sKey == "size") then
            for _, nSize in ipairs(_aFontSizes) do if (nSize == vValue) then bValid = true; end end
        else
            local tDefinition = _tDefinitions[sKey];
            if (tDefinition) then
                bValid = type(tDefinition.default) == "boolean" and type(vValue) == "boolean";
                if (type(tDefinition.default) == "number") then
                    bValid = type(vValue) == "number" and vValue == math.floor(vValue) and vValue >= tDefinition.min and vValue <= tDefinition.max;
                end
            end
        end
        assert(bValid, "Invalid editor option: "..tostring(sKey));
    end
    local tCombined = EditorSettings.get();
    for sKey, vValue in pairs(tValues) do tCombined[sKey] = vValue; end
    for _, tBinding in ipairs(_tBindings) do
        assert(validBinding(tCombined[tBinding.key], tCombined[tBinding.modifiers]), "Invalid or reserved shortcut for "..tBinding.label..". Use Ctrl/Alt with a letter, digit, Up/Down arrow, or F1-F12.");
    end
    local tSeen = {};
    for _, tBinding in ipairs(_tBindings) do
        if (tCombined[tBinding.key] ~= 0) then
            local sChord = tCombined[tBinding.key]..":"..tCombined[tBinding.modifiers];
            assert(not tSeen[sChord], "Editor commands cannot use the same shortcut.");
            tSeen[sChord] = true;
        end
    end
    for sKey, vValue in pairs(tValues) do
        local sSetting, sValue;
        if (sKey == "theme") then sSetting, sValue = "Theme", _tThemes[vValue + 1].name;
        elseif (sKey == "size") then sSetting, sValue = "FontSize", tostring(vValue);
        else
            sSetting = _tDefinitions[sKey].setting;
            sValue = type(vValue) == "boolean" and (vValue and "1" or "0") or tostring(vValue);
        end
        INIFile.SetValue(FS.AppCFG, "CodeEditor", sSetting, sValue);
    end
    for sKey, vValue in pairs(tValues) do _tCurrent[sKey] = vValue; end
    for tEntry in pairs(_tEditors) do tEntry.refresh(); end
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.set
@pulsarlua function EditorSettings.set
@desc Updates one preference through the validated batch setter.
@param any sKey Setting or field key.
@param any vValue Value.
!]]
function EditorSettings.set(sKey, vValue)
    EditorSettings.setMany({[sKey] = vValue});
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.bar
@pulsarlua function EditorSettings.bar
@desc Builds the theme, font-size, Reference, and Options toolbar, optionally sharing its row with a flexible Find bar; returns its controls and unregister callback.
@param any dParent Parent window.
@param any tControls Controls.
!]]
function EditorSettings.bar(dParent, tControls, tFindBar)
    local oBar = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local tNames, tSizes = {}, {};
    for _, tTheme in ipairs(_tThemes) do tNames[#tNames + 1] = tTheme.name; end
    for _, nSize in ipairs(_aFontSizes) do tSizes[#tSizes + 1] = tostring(nSize); end
    local oTheme = wx.wxChoice(dParent, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tNames);
    local oSize = wx.wxChoice(dParent, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, tSizes);
    local unregister = EditorSettings.register(dParent, tControls, function(tState)
        oTheme:SetSelection(tState.theme);
        oSize:SetStringSelection(tostring(tState.size));
    end);
    --[[!
    @fqxn CFS.Windows.EditorSettings.Private.Functions.set
    @desc Applies a toolbar preference change and reports any failure.
    @vis private
    @param any sKey Setting or field key.
    @param any nValue Value.
    !]]
    local function set(sKey, nValue)
        local bOK, sError = pcall(EditorSettings.set, sKey, nValue);
        if (not bOK) then require("Errors").report(sError); end
    end
    oTheme:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function() set("theme", oTheme:GetSelection()); end);
    oSize:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED, function() set("size", tonumber(oSize:GetStringSelection())); end);
    oBar:Add(wx.wxStaticText(dParent, wx.wxID_ANY, "Theme:"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 8);
    oBar:Add(oTheme, 0, wx.wxALIGN_CENTER_VERTICAL);
    oBar:Add(wx.wxStaticText(dParent, wx.wxID_ANY, "Font size:"), 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT + wx.wxRIGHT, 8);
    oBar:Add(oSize, 0, wx.wxALIGN_CENTER_VERTICAL);
    if (not tFindBar) then oBar:AddStretchSpacer(); end
    local oOptions = wx.wxButton(dParent, wx.wxID_ANY, "Options...");
    oOptions:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        local bOK, sError = pcall(function() require("Windows.EditorOptions").show(dParent); end);
        if (not bOK) then require("Errors").report(sError); end
    end);
    local oReference = wx.wxButton(dParent, wx.wxID_ANY, "Reference...");
    oReference:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        local bOK, sError = pcall(function() require("Windows.EnvironmentReference").show(dParent); end);
        if (not bOK) then require("Errors").report(sError); end
    end);
    oBar:Add(oReference, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 8);
    oBar:Add(oOptions, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 8);
    if (tFindBar) then
        local oSeparator = wx.wxStaticLine(dParent, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(1, 20), wx.wxLI_VERTICAL);
        oBar:Add(oSeparator, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT + wx.wxRIGHT, 8);
        oBar:Add(tFindBar.panel, 1, wx.wxALIGN_CENTER_VERTICAL);
    end
    return oBar, oTheme, oSize, unregister;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.prepareSave
@pulsarlua function EditorSettings.prepareSave
@desc Applies configured trailing-whitespace trimming and final-newline insertion to text.
@param any sText Text content.
!]]
function EditorSettings.prepareSave(sText)
    local tState = current();
    if (tState.trimTrailing) then
        sText = sText:gsub("[ \t]+(\r?\n)", "%1"):gsub("[ \t]+$", "");
    end
    if (tState.finalNewline and sText ~= "" and not sText:match("[\r\n]$")) then
        sText = sText..(sText:find("\r\n", 1, true) and "\r\n" or "\n");
    end
    return sText;
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.cleanControl
@pulsarlua function EditorSettings.cleanControl
@desc Cleans source whitespace as one undo action and returns the resulting editor text.
@param any oCode Code.
!]]
function EditorSettings.cleanControl(oCode)
    local sBefore = oCode:GetText();
    local sAfter = EditorSettings.prepareSave(sBefore);
    if (sBefore == sAfter) then return sAfter; end
    oCode:BeginUndoAction();
    if (current().trimTrailing) then
        for nLine = oCode:GetLineCount() - 1, 0, -1 do
            local nEnd = oCode:GetLineEndPosition(nLine);
            local nStart = nEnd;
            while (nStart > oCode:PositionFromLine(nLine)) do
                local nChar = oCode:GetCharAt(nStart - 1);
                if (nChar ~= 32 and nChar ~= 9) then break; end
                nStart = nStart - 1;
            end
            if (nStart < nEnd) then oCode:SetTargetStart(nStart); oCode:SetTargetEnd(nEnd); oCode:ReplaceTarget(""); end
        end
    end
    local sText = oCode:GetText();
    local sFinal = EditorSettings.prepareSave(sText);
    if (#sFinal > #sText) then oCode:InsertText(oCode:GetLength(), sFinal:sub(#sText + 1)); end
    oCode:EndUndoAction();
    return oCode:GetText();
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.findBar
@desc Creates a permanent Find bar for the active editor. Searches literal text with optional case and whole-word matching, wrapping at document boundaries.
@param userdata dParent Parent window.
@param function fGetCode Returns the currently active editor control.
@ret table tBar Panel, query/options controls, focus action, and search action.
!]]
function EditorSettings.findBar(dParent, fGetCode)
    local dBar = wx.wxPanel(dParent, wx.wxID_ANY);
    local oLayout = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oQuery = wx.wxTextCtrl(dBar, wx.wxID_ANY, "", wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxTE_PROCESS_ENTER);
    local oCase = wx.wxCheckBox(dBar, wx.wxID_ANY, "Aa");
    local oWhole = wx.wxCheckBox(dBar, wx.wxID_ANY, "Word");
    local oPrevious = wx.wxButton(dBar, wx.wxID_ANY, "<", wx.wxDefaultPosition, wx.wxSize(26, -1));
    local oNext = wx.wxButton(dBar, wx.wxID_ANY, ">", wx.wxDefaultPosition, wx.wxSize(26, -1));
    local oStatus = wx.wxStaticText(dBar, wx.wxID_ANY, "");
    oStatus:SetMinSize(wx.wxSize(70, -1));
    oQuery:SetMinSize(wx.wxSize(40, -1)); oQuery:SetHint("Find...");
    local oFindLabel = wx.wxStaticText(dBar, wx.wxID_ANY, "Find:");
    oCase:SetToolTip("Case-sensitive search"); oWhole:SetToolTip("Match whole words");
    oPrevious:SetToolTip("Previous match (Shift+Enter)"); oNext:SetToolTip("Next match (Enter)");
    local oMore = wx.wxButton(dBar, wx.wxID_ANY, "...", wx.wxDefaultPosition, wx.wxSize(26, -1));
    oMore:SetToolTip("Search options");
    oLayout:Add(oFindLabel, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oLayout:Add(oQuery, 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oLayout:Add(oCase, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oLayout:Add(oWhole, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oLayout:Add(oPrevious, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 4);
    oLayout:Add(oNext, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 6);
    oLayout:Add(oMore, 0, wx.wxALIGN_CENTER_VERTICAL + wx.wxRIGHT, 4);
    oLayout:Add(oStatus, 0, wx.wxALIGN_CENTER_VERTICAL);
    dBar:SetSizer(oLayout);
    local function layout()
        local bCompact = dBar:GetClientSize():GetWidth() < 440;
        oFindLabel:Show(not bCompact);
        oCase:Show(not bCompact); oWhole:Show(not bCompact); oMore:Show(bCompact);
        oStatus:Show(not bCompact and oStatus:GetLabel() ~= "");
        oQuery:SetToolTip(oStatus:GetLabel() == "" and "Find text" or oStatus:GetLabel());
        dBar:Layout();
    end
    oMore:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function()
        local oMenu = wx.wxMenu();
        local nCase, nWhole = wx.wxNewId(), wx.wxNewId();
        oMenu:AppendCheckItem(nCase, "Case sensitive"); oMenu:Check(nCase, oCase:GetValue());
        oMenu:AppendCheckItem(nWhole, "Whole word"); oMenu:Check(nWhole, oWhole:GetValue());
        oMenu:Connect(nCase, wx.wxEVT_COMMAND_MENU_SELECTED, function() oCase:SetValue(not oCase:GetValue()); end);
        oMenu:Connect(nWhole, wx.wxEVT_COMMAND_MENU_SELECTED, function() oWhole:SetValue(not oWhole:GetValue()); end);
        dBar:PopupMenu(oMenu); oMenu:delete();
    end);
    dBar:Connect(wx.wxEVT_SIZE, function(oEvent) layout(); oEvent:Skip(); end);
    layout();

    -- Search without changing the document or the editor's target/search state.
    local function search(bPrevious)
        local oCode, sQuery = fGetCode(), oQuery:GetValue();
        if (not oCode or sQuery == "") then oStatus:SetLabel(""); layout(); return false; end
        local nFlags = (oCase:GetValue() and wxstc.wxSTC_FIND_MATCHCASE or 0) | (oWhole:GetValue() and wxstc.wxSTC_FIND_WHOLEWORD or 0);
        local nLength = oCode:GetTextLength();
        local nStart = bPrevious and oCode:GetSelectionStart() or oCode:GetSelectionEnd();
        local nFound = oCode:FindText(nStart, bPrevious and 0 or nLength, sQuery, nFlags);
        local bWrapped = nFound < 0;

        if (bWrapped) then nFound = oCode:FindText(bPrevious and nLength or 0, nStart, sQuery, nFlags); end
        if (nFound < 0) then oStatus:SetLabel("Not found"); layout(); return false; end
        oCode:SetSelection(nFound, nFound + #sQuery); oCode:EnsureCaretVisible();
        oStatus:SetLabel(bWrapped and "Wrapped" or ""); layout();
        return true;
    end
    local function focus()
        local oCode = fGetCode();
        local sSelection = oCode and oCode:GetSelectedText() or "";
        if (sSelection ~= "" and not sSelection:find("[\r\n]")) then oQuery:ChangeValue(sSelection); end
        oQuery:SetFocus(); oQuery:SelectAll();
    end
    oQuery:Connect(wx.wxEVT_TEXT, function() oStatus:SetLabel(""); layout(); end);
    oQuery:Connect(wx.wxEVT_COMMAND_TEXT_ENTER, function() search(false); end);
    oQuery:Connect(wx.wxEVT_KEY_DOWN, function(oEvent)
        if (oEvent:GetKeyCode() == wx.WXK_RETURN and oEvent:ShiftDown()) then
            search(true);
        elseif (oEvent:GetKeyCode() == wx.WXK_ESCAPE) then
            local oCode = fGetCode(); if (oCode) then oCode:SetFocus(); end
        else oEvent:Skip(); end
    end);
    oPrevious:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() search(true); end);
    oNext:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() search(false); end);
    return {panel = dBar, query = oQuery, matchCase = oCase, wholeWord = oWhole, previous = oPrevious, next = oNext, status = oStatus, focus = focus, search = search};
end

--[[!
@fqxn CFS.Windows.EditorSettings.Functions.configure
@pulsarlua function EditorSettings.configure
@desc Configures language lexing, folding, bracket and selected-word highlighting, editable command bindings, auto-close, auto-indent, and shared preferences.
@param any oCode Code.
@param any sKind Kind.
@param function fFind Optional action to focus the permanent Find bar.
!]]
function EditorSettings.configure(oCode, sKind, fFind)
    oCode:SetLexer(sKind == "lua" and wxstc.wxSTC_LEX_LUA or sKind == "ini" and wxstc.wxSTC_LEX_PROPERTIES or wxstc.wxSTC_LEX_NULL);
    oCode:SetKeyWords(0, "and break do else elseif end for function goto if in local not or repeat return then until while");
    oCode:SetKeyWords(1, "false nil true");
    oCode:SetMarginType(0, wxstc.wxSTC_MARGIN_NUMBER);
    oCode:SetProperty("fold", "1"); oCode:SetProperty("fold.comment", "1");
    oCode:SetMarginType(1, wxstc.wxSTC_MARGIN_SYMBOL);
    oCode:SetMarginMask(1, wxstc.wxSTC_MASK_FOLDERS);
    oCode:SetMarginSensitive(1, true); oCode:SetMarginWidth(1, sKind == "lua" and 16 or 0);
    local tMarkers = {
        {wxstc.wxSTC_MARKNUM_FOLDER, wxstc.wxSTC_MARK_BOXPLUS},
        {wxstc.wxSTC_MARKNUM_FOLDEROPEN, wxstc.wxSTC_MARK_BOXMINUS},
        {wxstc.wxSTC_MARKNUM_FOLDERSUB, wxstc.wxSTC_MARK_VLINE},
        {wxstc.wxSTC_MARKNUM_FOLDERTAIL, wxstc.wxSTC_MARK_LCORNER},
        {wxstc.wxSTC_MARKNUM_FOLDEREND, wxstc.wxSTC_MARK_BOXPLUSCONNECTED},
        {wxstc.wxSTC_MARKNUM_FOLDEROPENMID, wxstc.wxSTC_MARK_BOXMINUSCONNECTED},
        {wxstc.wxSTC_MARKNUM_FOLDERMIDTAIL, wxstc.wxSTC_MARK_TCORNER},
    };
    for _, tMarker in ipairs(tMarkers) do oCode:MarkerDefine(tMarker[1], tMarker[2]); end
    local nMatchStart, nMatchEnd;
    -- Indicator 8 belongs to selected-word matches; leave other indicators intact.
    local function clearMatches()
        if (nMatchStart == nil) then return; end
        local nPrevious = oCode:GetIndicatorCurrent();
        oCode:SetIndicatorCurrent(_nWordIndicator); oCode:IndicatorClearRange(0, oCode:GetTextLength());
        oCode:SetIndicatorCurrent(nPrevious); nMatchStart, nMatchEnd = nil, nil;
    end
    oCode:Connect(wxstc.wxEVT_STC_DOUBLECLICK, function(oEvent)
        clearMatches();
        local nPosition = oEvent:GetPosition();
        if (nPosition < 0) then oEvent:Skip(); return; end
        local nStart = oCode:WordStartPosition(nPosition, true);
        local nEnd = oCode:WordEndPosition(nPosition, true);
        local sWord = oCode:GetTextRange(nStart, nEnd);
        if (sWord == "" or not sWord:match("^[%w_]+$")) then oEvent:Skip(); return; end
        nMatchStart, nMatchEnd = nStart, nEnd;
        local nPrevious, nSearch = oCode:GetIndicatorCurrent(), 0;
        oCode:SetIndicatorCurrent(_nWordIndicator);

        while (nSearch < oCode:GetTextLength()) do
            local nFound = oCode:FindText(nSearch, oCode:GetTextLength(), sWord, wxstc.wxSTC_FIND_MATCHCASE | wxstc.wxSTC_FIND_WHOLEWORD);
            if (nFound < 0) then break; end
            if (nFound ~= nStart) then oCode:IndicatorFillRange(nFound, #sWord); end
            nSearch = nFound + #sWord;
        end

        oCode:SetIndicatorCurrent(nPrevious); oEvent:Skip();
    end);
    oCode:Connect(wxstc.wxEVT_STC_MODIFIED, function(oEvent)
        if ((oEvent:GetModificationType() & (wxstc.wxSTC_MOD_INSERTTEXT | wxstc.wxSTC_MOD_DELETETEXT)) ~= 0) then
            clearMatches();
            _tScrollWidthDirty[oCode] = true;
        end
        oEvent:Skip();
    end);
    oCode:Connect(wx.wxEVT_KEY_DOWN, function(oEvent)
        local tState = current();
        local nModifiers = oEvent:GetModifiers() & (wx.wxMOD_CONTROL | wx.wxMOD_SHIFT | wx.wxMOD_ALT);
        local nKey = oEvent:GetKeyCode();
        if (tState.findKey ~= 0 and nKey == tState.findKey and nModifiers == tState.findModifiers and fFind) then
            clearMatches(); fFind();
        elseif (tState.duplicateLineKey ~= 0 and nKey == tState.duplicateLineKey and nModifiers == tState.duplicateLineModifiers) then
            clearMatches(); oCode:LineDuplicate();
        elseif (tState.moveLineUpKey ~= 0 and nKey == tState.moveLineUpKey and nModifiers == tState.moveLineUpModifiers) then
            clearMatches(); oCode:MoveSelectedLinesUp();
        elseif (tState.moveLineDownKey ~= 0 and nKey == tState.moveLineDownKey and nModifiers == tState.moveLineDownModifiers) then
            clearMatches(); oCode:MoveSelectedLinesDown();
        else oEvent:Skip(); end
    end);
    --Mouse events expose individual modifier states, not wxKeyEvent.GetModifiers.
    local nWheelRemainder = 0;
    oCode:Connect(wx.wxEVT_MOUSEWHEEL, function(oEvent)
        if (oEvent:ControlDown() or not oEvent:ShiftDown() or oEvent:AltDown()
            or oEvent:GetWheelAxis() ~= wx.wxMOUSE_WHEEL_VERTICAL) then
            nWheelRemainder = 0;
            oEvent:Skip();
            return;
        end
        local nDelta = oEvent:GetWheelDelta();
        if (nDelta <= 0) then oEvent:Skip(); return; end
        nWheelRemainder = nWheelRemainder + oEvent:GetWheelRotation() / nDelta;
        local nSteps = nWheelRemainder > 0 and math.floor(nWheelRemainder) or math.ceil(nWheelRemainder);
        nWheelRemainder = nWheelRemainder - nSteps;
        if (nSteps == 0) then return; end
        local nStepWidth = math.max(1, oCode:TextWidth(wxstc.wxSTC_STYLE_DEFAULT, "M")) * math.max(1, math.min(10, oEvent:GetLinesPerAction()));
        local nTextWidth = oCode:GetClientSize():GetWidth() - oCode:GetMarginLeft() - oCode:GetMarginRight();
        for nMargin = 0, 4 do nTextWidth = nTextWidth - oCode:GetMarginWidth(nMargin); end
        local nMaximum = math.max(0, oCode:GetScrollWidth() - nTextWidth);
        oCode:SetXOffset(math.max(0, math.min(nMaximum, oCode:GetXOffset() - nSteps * nStepWidth)));
    end);
    oCode:Connect(wxstc.wxEVT_STC_MARGINCLICK, function(oEvent)
        if (oEvent:GetMargin() == 1) then oCode:ToggleFold(oCode:LineFromPosition(oEvent:GetPosition())); end
    end);
    oCode:Connect(wxstc.wxEVT_STC_CHARADDED, function(oEvent)
        local nKey = oEvent:GetKey();
        local tPairs = {[40] = ")", [91] = "]", [123] = "}", [34] = '"', [39] = "'"};
        if (current().autoClose and tPairs[nKey]) then
            local nPosition = oCode:GetCurrentPos();
            oCode:Colourise(0, nPosition);
            local nStyle = oCode:GetStyleAt(math.max(0, nPosition - 2));
            local bLiteral = sKind == "lua" and (nStyle == wxstc.wxSTC_LUA_COMMENT or nStyle == wxstc.wxSTC_LUA_COMMENTLINE or nStyle == wxstc.wxSTC_LUA_COMMENTDOC or nStyle == wxstc.wxSTC_LUA_STRING or nStyle == wxstc.wxSTC_LUA_CHARACTER or nStyle == wxstc.wxSTC_LUA_LITERALSTRING);
            if (not bLiteral and (nPosition < 2 or oCode:GetCharAt(nPosition - 2) ~= 92)) then oCode:InsertText(nPosition, tPairs[nKey]); end
        end
        if (current().autoIndent and nKey == 10) then
            local nLine = oCode:LineFromPosition(oCode:GetCurrentPos());
            if (nLine > 0) then
                oCode:SetLineIndentation(nLine, oCode:GetLineIndentation(nLine - 1));
                oCode:GotoPos(oCode:GetLineIndentPosition(nLine));
            end
        end
        oEvent:Skip();
    end);
    oCode:Connect(wx.wxEVT_SIZE, function(oEvent)
        updateScrollWidth(oCode);
        oEvent:Skip();
    end);
    oCode:Connect(wxstc.wxEVT_STC_UPDATEUI, function(oEvent)
        if (_tScrollWidthDirty[oCode]) then updateScrollWidth(oCode); end
        if (nMatchStart ~= nil and (oCode:GetSelectionStart() ~= nMatchStart or oCode:GetSelectionEnd() ~= nMatchEnd)) then clearMatches(); end
        local bOK, sError = pcall(matchBrackets, oCode);
        if (not bOK) then require("Errors").report(sError); end
        oEvent:Skip();
    end);
    EditorSettings.apply(oCode);
end
--[[!
@fqxn CFS.Windows.EditorSettings.Functions.count
@pulsarlua function EditorSettings.count
@desc Counts active editor registrations.
!]]
function EditorSettings.count()
    local nCount = 0;
    for _ in pairs(_tEditors) do nCount = nCount + 1; end
    return nCount;
end
return EditorSettings;
