--[[!
@fqxn CFS.Modules.ProcSys.CSV
@desc
<section aria-label="Card Data Processing overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">Card Data Processing</h2><p style="font-size:1.15rem;margin:0">The CSV processor connects entered values with the values used to draw a card.</p></div>
<h3>How it fits into your work</h3><p>It reads source rows by column name, evaluates designated code cells, and applies the row processor. The two grids can then show source and result side by side.</p>
<figure style="margin:1.5rem 0"><figcaption style="font-weight:700;margin-bottom:.8rem">The big picture</figcaption><div role="img" aria-label="Base Data then Code cells and RowProc then Final Data" style="display:flex;flex-wrap:wrap;align-items:center;gap:.7rem"><span style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0">Base Data</span><span aria-hidden="true" style="color:var(--accent)">→</span><span style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0">Code cells and RowProc</span><span aria-hidden="true" style="color:var(--accent)">→</span><span style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0">Final Data</span></div></figure>
<h3>Follow the handoffs</h3><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,260px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)">What enters and what comes out</h3><p style="margin:0">The processor receives column headings, the entered rows, the row-processing function, and the list of code columns. It produces a processed version of each row while keeping the entered values available. Base Data shows what you supplied; Final Data shows what processing produced.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)">From an edit to a preview</h3><p style="margin:0">Changing a base cell runs processing for that row. If processing fails, the cell operation restores its previous base value rather than accepting a partly processed edit. Selecting a row makes its drawing values available to the user environment and Forge. The processor prepares the values; Forge turns them into artwork.</p></article>
</div>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys">Processing System</a></h3><p style="margin:0">ProcSys keeps project files, card values, and the preview working together as you edit.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.UserEnv">User Environment</a></h3><p style="margin:0">UserEnv is the shared workspace where game scripts find configuration, helper values, and the APIs Studio exposes.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.DataSession">Shared Data Session</a></h3><p style="margin:0">The shared session keeps both grids looking at the same underlying cards.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Modules.ProcSys.Save">Card Data Saving</a></h3><p style="margin:0">The save service protects the connection between edited card data and disk files.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">Name is required and case-insensitive duplicate column names are rejected. Sorting or filtering a view does not rewrite stored source-row order.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual functions, inputs, and results.</p>
</section>
!]]

-- WX data processing. The retained AMS implementation below is not executed.
-- TODO Restore live-file watchers, named row filters, saving, backup, and rendering
-- when their ports are complete. This stage only reads linked game files.
local CSV = {};

--[[!
@fqxn CFS.Modules.ProcSys.CSV.COLUMN_TYPE
@pulsarlua table CSV.COLUMN_TYPE
@desc Read-only column types shared by all card sets. Uppercase member names return uppercase metadata values. TEXT is the default; MULTILINE means multiline text. DataGrid supplies the native editors; CHECKLIST is a single checkbox.
@field string CODE CODE
@field string TEXT TEXT
@field string DROPDOWN DROPDOWN
@field string TOGGLE TOGGLE
@field string CHECKLIST CHECKLIST
@field string SPINNER SPINNER
@field string COLOR COLOR
@field string IMAGE IMAGE
@field string MULTILINE MULTILINE
@field string MULTISELECT MULTISELECT; permits selecting multiple configured options.
@note Types describe Studio's interpretation and presentation of cell data; assigning a type must not rewrite Data.csv values. Metadata readers and writers must normalize type names to uppercase. Blank custom cells remain distinct from populated values; invalid nonempty cells are never repaired automatically.
!]]
local _tColumnTypes = {
    CODE        = "CODE",
    TEXT        = "TEXT",
    DROPDOWN    = "DROPDOWN",
    TOGGLE      = "TOGGLE",
    CHECKLIST   = "CHECKLIST",
    SPINNER     = "SPINNER",
    COLOR       = "COLOR",
    IMAGE       = "IMAGE",
    MULTILINE   = "MULTILINE",
    MULTISELECT = "MULTISELECT",
};
local _tColumnType = setmetatable({}, {
    __index = _tColumnTypes,
    __newindex = function()
        error("Cannot modify read-only CSV.COLUMN_TYPE.", 2);
    end,
    __pairs = function()
        return function(_, sKey) return next(_tColumnTypes, sKey); end, nil, nil;
    end,
    __metatable = false,
});

setmetatable(CSV, {
    __index = function(_, sKey)
        if (sKey == "COLUMN_TYPE") then return _tColumnType; end
    end,
    __newindex = function(tModule, sKey, vValue)
        if (sKey == "COLUMN_TYPE") then
            error("Cannot replace read-only CSV.COLUMN_TYPE.", 2);
        end
        rawset(tModule, sKey, vValue);
    end,
    __metatable = false,
});

-- TODO Revisit column ordering later. Data.csv alone determines column order;
-- the order of metadata rows in Columns.csv does not determine it.

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.syncColumns
@desc Returns detached settings records matching the data headers. Retains settings by case-insensitive name, defaults new columns to TEXT, and removes deleted columns. External renames retain settings only when the metadata Name is also renamed. Does not change cell values or header order.
@param table tHeaders Data.csv headers.
@param table tTypes Existing records or type strings. Records contain Type, Off, On, Choices, NumberType, ErrorOnEmpty and EmptyColor.
@return table Normalized settings records.
!]]
function CSV.syncColumns(tHeaders, tTypes)
    local tByName, tResult, tSeen = {}, {}, {};
    for sName, vColumn in pairs(tTypes or {}) do
        assert(rawtype(sName) == "string" and sName ~= "", "Columns.csv requires a column name.");
        local sKey = sName:upper();
        assert(not tByName[sKey], "Duplicate Columns.csv name: "..sName);
        local tColumn = rawtype(vColumn) == "table" and vColumn or {Type = vColumn};
        local sType = tColumn.Type;
        assert(rawtype(sType) == "string", "Column type must be text.");
        sType = sType:match("^%s*(.-)%s*$"):upper();
        if (sType == "") then sType = _tColumnTypes.TEXT; end
        assert(_tColumnTypes[sType], "Unknown column type: "..sType);
        local tChoices, tChoiceSeen = {}, {};
        for nIndex, sChoice in ipairs(tColumn.Choices or {}) do
            assert(rawtype(sChoice) == "string" and sChoice ~= "" and not tChoiceSeen[sChoice], "Choices must be distinct nonempty strings.");
            tChoices[nIndex], tChoiceSeen[sChoice] = sChoice, true;
        end
        local sOff = tColumn.Off == nil and "false" or tColumn.Off;
        local sOn = tColumn.On == nil and "true" or tColumn.On;
        assert(rawtype(sOff) == "string" and rawtype(sOn) == "string" and sOff ~= "" and sOn ~= "" and sOff ~= sOn, "Off and on values must be distinct nonempty strings; blank is reserved for empty.");
        local sNumberType = tColumn.NumberType or "INTEGER";
        assert(sNumberType == "INTEGER" or sNumberType == "FLOAT", "Choose INTEGER or FLOAT for a spinner.");
        local sEmptyColor = tColumn.EmptyColor or "#E6E6E6";
        assert(rawtype(sEmptyColor) == "string" and sEmptyColor:match("^#%x%x%x%x%x%x$"), "Empty background color must be #RRGGBB.");
        assert(tColumn.ErrorOnEmpty == nil or rawtype(tColumn.ErrorOnEmpty) == "boolean", "Error on empty must be boolean.");
        tByName[sKey] = {Type = sType, Off = sOff, On = sOn, Choices = tChoices, NumberType = sNumberType, ErrorOnEmpty = tColumn.ErrorOnEmpty == true, EmptyColor = sEmptyColor:upper()};
    end
    for _, sHeader in ipairs(tHeaders) do
        local sKey = sHeader:upper();
        assert(not tSeen[sKey], "Duplicate data column: "..sHeader);
        tSeen[sKey] = true;
        tResult[sHeader] = tByName[sKey] or {Type = _tColumnTypes.TEXT, Off = "false", On = "true", Choices = {}, NumberType = "INTEGER", ErrorOnEmpty = false, EmptyColor = "#E6E6E6"};
    end
    return tResult;
end

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.readChoices
@desc Reads a Lua list of quoted strings without executing expressions. Blank represents an empty list. Only individual quoted literals are evaluated to decode Lua escapes.
@param string sText List text.
@return table String choices.
!]]
function CSV.readChoices(sText)
    if (sText == "") then return {}; end
    local nPosition, tResult = 1, {};
    local function fSpace()
        local _, nEnd = sText:find("^%s*", nPosition);
        nPosition = (nEnd or nPosition - 1) + 1;
    end
    fSpace(); assert(sText:sub(nPosition, nPosition) == "{", "Use a Lua string list, such as {\"Flying\", \"Fast\"}.");
    nPosition = nPosition + 1; fSpace();
    while (sText:sub(nPosition, nPosition) ~= "}") do
        local nStart = nPosition;
        local sQuote = sText:sub(nPosition, nPosition);
        assert(sQuote == '"' or sQuote == "'", "List entries must be quoted strings.");
        nPosition = nPosition + 1;
        while (nPosition <= #sText and sText:sub(nPosition, nPosition) ~= sQuote) do
            if (sText:sub(nPosition, nPosition) == "\\") then nPosition = nPosition + 1; end
            nPosition = nPosition + 1;
        end
        assert(nPosition <= #sText, "Unterminated choice string.");
        local fLiteral = assert(load("return "..sText:sub(nStart, nPosition), "Column choice", "t", {}));
        tResult[#tResult + 1] = fLiteral();
        nPosition = nPosition + 1; fSpace();
        local sNext = sText:sub(nPosition, nPosition);
        assert(sNext == "," or sNext == "}", "Separate choices with commas.");
        if (sNext == ",") then nPosition = nPosition + 1; fSpace(); end
    end
    nPosition = nPosition + 1; fSpace();
    assert(nPosition > #sText, "Unexpected text after choice list.");
    return tResult;
end

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.writeChoices
@desc Encodes a list with Lua string quoting, preserving commas, quotes and line breaks.
@param table tChoices String list.
@return string Lua list.
!]]
function CSV.writeChoices(tChoices)
    local tParts = {};
    for nIndex, sChoice in ipairs(tChoices) do tParts[nIndex] = string.format("%q", sChoice); end
    return "{"..table.concat(tParts, ", ").."}";
end

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.readColumns
@desc Parses Name,Type and optional settings fields, then synchronizes records to data headers. Empty metadata defaults all columns to TEXT. Old code-column list files are not supported.
@param table tHeaders Data.csv headers.
@param string sText Metadata bytes.
@return table Normalized settings records.
!]]
function CSV.readColumns(tHeaders, sText)
    local tTypes = {};
    sText = sText:gsub("^\239\187\191", "");
    if (sText:match("%S")) then
        local tRows, tFields = FTCSV.parse(sText, CSV_DELIMITER, {loadFromString = true});
        local tFieldMap = {};
        for _, sField in ipairs(tFields) do
            local sKey = sField:upper();
            assert(({NAME = true, TYPE = true, OFF = true, ON = true, CHOICES = true, NUMBERTYPE = true, ERRORONEMPTY = true, EMPTYCOLOR = true})[sKey] and not tFieldMap[sKey], "Unknown or duplicate Columns.csv field: "..sField);
            tFieldMap[sKey] = sField;
        end
        assert(tFieldMap.NAME and tFieldMap.TYPE, "Columns.csv requires Name and Type fields.");
        for _, tRow in ipairs(tRows) do
            local sName = tRow[tFieldMap.NAME];
            assert(sName and sName:match("%S"), "Columns.csv contains an empty column name.");
            assert(tTypes[sName] == nil, "Duplicate Columns.csv name: "..sName);
            local sRequired = tFieldMap.ERRORONEMPTY and tRow[tFieldMap.ERRORONEMPTY] or "false";
            assert(sRequired == "true" or sRequired == "false", "ErrorOnEmpty must be true or false.");
            tTypes[sName] = {
                Type = tRow[tFieldMap.TYPE] or "",
                Off = tFieldMap.OFF and tRow[tFieldMap.OFF] or nil,
                On = tFieldMap.ON and tRow[tFieldMap.ON] or nil,
                Choices = CSV.readChoices(tFieldMap.CHOICES and tRow[tFieldMap.CHOICES] or ""),
                NumberType = tFieldMap.NUMBERTYPE and tRow[tFieldMap.NUMBERTYPE] or nil,
                ErrorOnEmpty = sRequired == "true",
                EmptyColor = tFieldMap.EMPTYCOLOR and tRow[tFieldMap.EMPTYCOLOR] or nil,
            };
        end
    end
    return CSV.syncColumns(tHeaders, tTypes);
end

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.writeColumns
@desc Encodes one complete settings record per data column. Metadata row order has no effect on Data.csv. Never writes or transforms card cell values.
@param table tHeaders Data.csv headers.
@param table tTypes Column settings map.
@return string Columns.csv contents.
!]]
function CSV.writeColumns(tHeaders, tTypes)
    local tColumns = CSV.syncColumns(tHeaders, tTypes);
    local tRows = {};
    for _, sHeader in ipairs(tHeaders) do
        local tColumn = tColumns[sHeader];
        tRows[#tRows + 1] = {Name = sHeader, Type = tColumn.Type, Off = tColumn.Off, On = tColumn.On, Choices = CSV.writeChoices(tColumn.Choices), NumberType = tColumn.NumberType, ErrorOnEmpty = tostring(tColumn.ErrorOnEmpty), EmptyColor = tColumn.EmptyColor};
    end
    local tFields = {"Name", "Type", "Off", "On", "Choices", "NumberType", "ErrorOnEmpty", "EmptyColor"};
    if (#tRows == 0) then return table.concat(tFields, ",").."\r\n"; end
    return FTCSV.encode(tRows, CSV_DELIMITER, {fieldsToKeep = tFields});
end

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.checkCell
@desc Validates custom-control source text without changing it. Returns validity, a correction message, and parsed values where applicable. Blank is a separate state and is allowed unless ErrorOnEmpty is enabled.
@param table tColumn Cached settings.
@param string sValue Exact source value.
@return boolean bValid True if the cell value passes validation.
@return string|nil Error explanation.
@return any Parsed value.
!]]
function CSV.checkCell(tColumn, sValue)
    local sType = tColumn.Type;
    if (sType == "TEXT" or sType == "CODE") then return true; end
    if (sValue == "") then return not tColumn.ErrorOnEmpty, tColumn.ErrorOnEmpty and "Empty value is not allowed." or nil; end
    local bOK, vResult = pcall(function()
        if (sType == "TOGGLE" or sType == "CHECKLIST") then
            assert(sValue == tColumn.Off or sValue == tColumn.On, "Value must match the configured off or on text exactly.");
            return sValue == tColumn.On;
        elseif (sType == "SPINNER") then
            local nValue = tonumber(sValue);
            assert(nValue and nValue == nValue and math.abs(nValue) < math.huge, "Enter a finite number.");
            assert(tColumn.NumberType == "FLOAT" or nValue % 1 == 0, "This column requires an integer.");
            return nValue;
        elseif (sType == "COLOR") then
            local tChannels = {};
            for sPart in (sValue..","):gmatch("(.-),") do
                local nChannel = tonumber(sPart);
                assert(nChannel and nChannel % 1 == 0 and nChannel >= 0 and nChannel <= 255, "RGBA channels must be integers from 0 to 255.");
                tChannels[#tChannels + 1] = nChannel;
            end
            assert(#tChannels == 4, "Use four comma-separated RGBA channels.");
            return tChannels;
        elseif (sType == "DROPDOWN" or sType == "MULTISELECT") then
            local tAllowed, tSeen = {}, {};
            for _, sChoice in ipairs(tColumn.Choices) do tAllowed[sChoice] = true; end
            local tValues = sType == "MULTISELECT" and CSV.readChoices(sValue) or {sValue};
            assert(#tValues > 0, "Use a blank cell for no selection.");
            for _, sChoice in ipairs(tValues) do
                assert(tAllowed[sChoice] and not tSeen[sChoice], "Value must contain distinct configured choices.");
                tSeen[sChoice] = true;
            end
            return tValues;
        elseif (sType == "IMAGE") then
            local sPath, nDepth = sValue:gsub("\\", "/"), 0;
            assert(not sPath:match("^/") and not sPath:find(":", 1, true) and not sPath:find("[%c]"), "Use a resource-relative image path.");
            for sPart in sPath:gmatch("[^/]+") do
                if (sPart == "..") then nDepth = nDepth - 1;
                elseif (sPart ~= ".") then nDepth = nDepth + 1; end
                assert(nDepth >= 0, "Image path leaves the resource folder.");
            end
            assert(nDepth > 0, "Enter an image file path.");
        end
        return sValue;
    end);
    if (bOK) then return true, nil, vResult; end
    return false, tostring(vResult):gsub("^.-:%d+: ", ""), nil;
end

--[[!
@fqxn CFS.Modules.ProcSys.CSV.Functions.create
@pulsarlua function CSV.create
@desc Processes base rows and code cells into final data, returning editing, row processing, selection, and processor replacement operations.
@param any tHeaders Ordered column headers.
@param any tBase Base.
@param any fRowProc Row proc.
@param table tColumnTypes Column name to settings record or type string.
@param any UserEnv User env.
@param any fProgress Progress.
!]]
function CSV.create(tHeaders, tBase, fRowProc, tColumnTypes, UserEnv, fProgress)
    local tColumns = CSV.syncColumns(tHeaders, tColumnTypes);
    local tCodeColumns = {};
    for sHeader, tColumn in pairs(tColumns) do
        if (tColumn.Type == _tColumnTypes.CODE) then tCodeColumns[sHeader] = true; end
    end
    local tData = {
        headers     = tHeaders,
        base        = tBase,
        final       = {},
        codeColumns = tCodeColumns,
        codeReturns = {},
    };
    local tHeaderMap = {};

    for _, sHeader in ipairs(tHeaders) do
        assert(not tHeaderMap[sHeader:upper()], "Duplicate case-insensitive column: "..sHeader);
        tHeaderMap[sHeader:upper()] = sHeader;
    end

    assert(tHeaderMap.NAME, "The CSV requires a Name column.");

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Private.Functions.rowView
    @desc Creates a read-only row view supporting numeric and named column access.
    @param any tRow Row.
    @param any nRow Row.
    @vis private
    !]]
    local function rowView(tRow, nRow)
        return setmetatable({}, {
            __index = function(t, vKey)
                local sHeader = rawtype(vKey) == "number" and tHeaders[vKey] or tHeaderMap[tostring(vKey):upper()];
                return sHeader and tRow[sHeader];
            end,
            __newindex = function() error("Cannot modify a processing row.", 2); end,
            __len = function() return #tHeaders; end,
            __bnot = function() return nRow; end,
            __pairs = function()
                local nColumn = 0;
                return function()
                    nColumn = nColumn + 1;
                    local sHeader = tHeaders[nColumn];
                    if (sHeader) then return nColumn, sHeader, tRow[sHeader]; end
                end
            end,
        });
    end

    -- Build a replacement model before committing structural changes.
    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.rebuild
    @desc Creates a newly processed data object using the replacement headers, rows, and code-column definitions.
    @param any tNewHeaders New headers.
    @param any tNewBase New base.
    @param table tNewColumnTypes New column types, or nil to retain cached types.
    @vis public
    !]]
    function tData.rebuild(tNewHeaders, tNewBase, tNewColumnTypes)
        return CSV.create(tNewHeaders, tNewBase, fRowProc, tNewColumnTypes or tColumns, UserEnv);
    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.getColumnTypes
    @desc Returns a detached copy of the cached column types. No file access occurs.
    @return table Column type map.
    !]]
    function tData.getColumnTypes()
        local tCopy = {};
        for sHeader, tColumn in pairs(tColumns) do tCopy[sHeader] = tColumn.Type; end
        return tCopy;
    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.getColumns
    @desc Returns detached cached metadata including nested choices. No disk access occurs.
    @return table Column records.
    !]]
    function tData.getColumns()
        return CSV.syncColumns(tHeaders, tColumns);
    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.getColumnType
    @desc Looks up a cached column type by case-insensitive name or one-based index. Unknown columns return nil. No file access occurs.
    @param string|number vColumn Column name or index.
    @return string|nil Column type.
    !]]
    function tData.getColumnType(vColumn)
        local sHeader = rawtype(vColumn) == "number" and tHeaders[vColumn] or tHeaderMap[tostring(vColumn):upper()];
        return sHeader and tColumns[sHeader].Type;
    end


    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.processRow
    @desc Processes base values and code-cell results into one final row and retains code return values for rendering.
    @param any nRow Row.
    @vis public
    !]]
    function tData.processRow(nRow)
        local tBaseRow   = assert(tBase[nRow], "Source row is unavailable.");
        local tFinalRow  = {};
        local tReturns   = {};
        local wUser      = UserEnv.Get();
        local tOldRow    = wUser._tRow;
        local tRow       = rowView(tBaseRow, nRow);

        UserEnv.ProcSysUpdateRoot({_tRow = tRow});
        local bOK, sError = xpcall(function()
            for nColumn, sHeader in ipairs(tHeaders) do
                local sText = tBaseRow[sHeader] or "";

                if (sHeader:upper() == "NAME") then
                    tFinalRow[sHeader] = sText;
                elseif (tCodeColumns[sHeader]) then
                    if (sText == "") then
                        tFinalRow[sHeader] = "";
                    else
                        local bCodeOK, vCodeResult = xpcall(function()
                            local sCode = base64.dec(sText);
                            local fChunk, sCompileError = load(sCode, "Code cell - row "..nRow.." - "..sHeader, "t", wUser);
                            assert(fChunk, sCompileError);
                            local fCode = fChunk();
                            assert(rawtype(fCode) == "function", "Code cell must return a function.");
                            return fCode();
                        end, debug.traceback);
                        if (bCodeOK) then
                            tReturns[sHeader] = vCodeResult;
                            tFinalRow[sHeader] = "COMPILED";
                        else
                            tFinalRow[sHeader] = "ERROR";
                            CFS.Log.Warning(vCodeResult);
                        end
                    end
                else
                    --[[!
                    @fqxn CFS.Modules.ProcSys.CSV.Private.Functions.getFinalValue
                    @desc Resolves a final column value for code-cell evaluation, rejecting unknown column names.
                    @param any sColumn Column.
                    @param any vCoerce Coerce.
                    @vis private
                    !]]
                    local function getFinalValue(sColumn, vCoerce)
                        local sActual = assert(tHeaderMap[sColumn:upper()], "Unknown final column: "..sColumn);
                        local sValue = tFinalRow[sActual] or "";
                        if (vCoerce == PROCSYS_TO_NUMBER) then
                            return tonumber((sValue:collapse())) or sValue;
                        end
                        return sValue;
                    end

                    local vResult = fRowProc(nRow, nColumn, sHeader, tRow, sText, getFinalValue);
                    -- Preserve the original processor's string-return contract.
                    tFinalRow[sHeader] = rawtype(vResult) == "string" and vResult or sText;
                end
            end
        end, debug.traceback);
        wUser._tRow = tOldRow;
        assert(bOK, sError);
        tData.final[nRow] = tFinalRow;
        tData.codeReturns[nRow] = tReturns;
        return tFinalRow;
    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.setRowProcessor
    @desc Replaces the row processor after validating that it is callable.
    @param any fProcessor Processor.
    @vis public
    !]]
    function tData.setRowProcessor(fProcessor)
        assert(rawtype(fProcessor) == "function", "RowProc must return a function.");
        fRowProc = fProcessor;
    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.edit
    @desc Processes a changed source cell and restores its old base value if processing fails.
    @param any nRow Row.
    @param any sHeader Header.
    @param any sValue Value.
    @vis public
    !]]
    function tData.edit(nRow, sHeader, sValue)
        assert(tHeaderMap[sHeader:upper()] == sHeader, "Unknown editable column.");
        local sOldValue = tBase[nRow][sHeader];
        tBase[nRow][sHeader] = sValue;
        local bOK, tResult = pcall(tData.processRow, nRow);
        if (not bOK) then
            tBase[nRow][sHeader] = sOldValue;
            error(tResult, 0);
        end
        return tResult;
    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.select
    @desc Builds the selected render row using current code return values and publishes it to UserEnv and Forge. A silent temporary selection does not dirty preview state.
    @param any nRow Row.
    @vis public
    !]]
    function tData.select(nRow, bSilent)
        local tFinalRow = assert(tData.final[nRow]);
        local tRenderRow = {};
        for _, sHeader in ipairs(tHeaders) do
            if (tCodeColumns[sHeader]) then
                tRenderRow[sHeader] = tData.codeReturns[nRow][sHeader];
            else
                tRenderRow[sHeader] = tFinalRow[sHeader];
            end
        end
        local tRow = rowView(tRenderRow, nRow);
        UserEnv.ProcSysUpdateRoot({_tRow = tRow});
        Forge.SetActiveRow(tRow, bSilent);

    end

    --[[!
    @fqxn CFS.Modules.ProcSys.CSV.Data.withRow
    @desc Runs one draw or export with current processed values and code returns. Restores both row environments after success or failure without requesting preview redraws, including when the previous row was nil.
    @param number nRow Source row to render.
    @param function fAction Drawing or export action.
    !]]
    function tData.withRow(nRow, fAction)
        local wUser = UserEnv.Get();
        local tOldRow, tOldActive = wUser._tRow, Forge.GetActiveRow();
        local bOK, sError = xpcall(function()
            tData.select(nRow, true);
            fAction();
        end, debug.traceback);
        wUser._tRow = tOldRow;
        Forge.SetActiveRow(tOldActive, true);
        assert(bOK, sError);
    end

    local nLastProgress = os.clock();
    if (fProgress) then fProgress(0, #tBase); end
    for nRow in ipairs(tBase) do
        tData.processRow(nRow);
        if (fProgress and (nRow == #tBase or os.clock() - nLastProgress >= 0.1)) then
            fProgress(nRow, #tBase);
            nLastProgress = os.clock();
        end
    end

    return tData;
end

return CSV;
