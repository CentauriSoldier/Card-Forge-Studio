-- Game orchestration remains Lua. The native host supplies resource access and
-- rendering; existing CSV processing preserves code cells and source-row identity.
local Session = {};
local CSV = require("ProcSys.CSV");

function Session.Load(sCardSet)
    local SanitizePath = require("Globals.ImportSystem").SanitizePath;
    sCardSet = SanitizePath(sCardSet);
    local function read(sPath)
        return Native.ReadResource(SanitizePath(sPath));
    end
    local oInfo = Ini(read(sCardSet.."/Info.ini"));
    local sName = oInfo.GetValue("SETTINGS", "Name");
    local nWidth = oInfo.GetValueNumber("SETTINGS", "CardWidth");
    local nHeight = oInfo.GetValueNumber("SETTINGS", "CardHeight");
    assert(nWidth > 0 and nHeight > 0, "Card dimensions must be positive.");
    Forge.SetCanvasSize(nWidth, nHeight);
    UserEnv.UserUpdateENV({});
    UserEnv.ProcSysUpdateRoot({
        STYLE = STYLE, _TABLE = 1, _NUMBER = 2,
        _pCardSet = sCardSet, _sCardSetID = sCardSet:match("([^/]+)$"),
        _sCardSetName = sName, _nCardWidth = nWidth, _nCardHeight = nHeight,
    }, true);
    local function run(sPath)
        return assert(load(read(sPath), "@"..sPath, "t", UserEnv.Get()))();
    end
    local tCFG = run("Scripts/CFG.lua");
    assert(rawtype(tCFG) == "table", "CFG must return a table.");
    UserEnv.UserUpdateCFG(tCFG);
    local tENV = run("Scripts/ENV.lua");
    assert(rawtype(tENV) == "table", "ENV must return a table.");
    UserEnv.UserUpdateENV(tENV);
    if (Native.ResourceExists("Scripts/Effects.lua")) then
        local tEffects = run("Scripts/Effects.lua");
        assert(rawtype(tEffects) == "table", "Effects.lua must return a table.");
        for sEffect, tEffect in pairs(tEffects) do
            assert(rawtype(sEffect) == "string" and rawtype(tEffect) == "table" and rawtype(tEffect.Shade) == "function", "Invalid game effect.");
            local nPadding = tEffect.Padding;
            assert(rawtype(nPadding) == "number" and nPadding >= 0 and nPadding <= 64 and nPadding == math.floor(nPadding), "Effect Padding must be an integer from 0 to 64.");
        end
        Effects = tEffects;
    end
    local fRowProc = run(sCardSet.."/RowProc.lua");
    assert(rawtype(fRowProc) == "function", "RowProc must return a function.");
    local sSource = read(sCardSet.."/Data.csv");
    local tBase, tHeaders = FTCSV.parse(sSource, CSV_DELIMITER, {loadFromString = true});
    -- Preserve the existing single-column FTCSV corrections.
    local bHeaderOnly = sSource:gsub("^\239\187\191", ""):match('^"?[Nn][Aa][Mm][Ee]"?[\r\n]+$');
    if (#tHeaders == 1 and not bHeaderOnly) then
        tBase, tHeaders = FTCSV.parse(sSource:gsub("\r?\n$", ""), CSV_DELIMITER, {loadFromString = true});
    elseif (#tHeaders == 1 and bHeaderOnly) then
        tBase = {};
    end
    local sColumns = Native.ResourceExists(sCardSet.."/Columns.csv") and read(sCardSet.."/Columns.csv") or "";
    local tColumns = CSV.readColumns(tHeaders, sColumns);
    local tData = CSV.create(tHeaders, tBase, fRowProc, tColumns, UserEnv);
    local fDraw, fDrawBack = run(sCardSet.."/Draw.lua"), run(sCardSet.."/DrawBack.lua");
    assert(rawtype(fDraw) == "function" and rawtype(fDrawBack) == "function", "Draw scripts must return functions.");
    local tView = require("Windows.DataSession").create({
        onEdit = function(nRow, sHeader, sValue) return tData.edit(nRow, sHeader, sValue); end,
        onSelection = function(nRow) if (nRow) then tData.select(nRow); end; end,
    });
    tView.setData(tData.headers, tData.base, tData.final, tData.codeColumns);
    -- Loading never writes metadata or CSV; saving is an explicit host operation.
    return {Name = sName, Width = nWidth, Height = nHeight, Data = tData,
        Draw = fDraw, DrawBack = fDrawBack, View = tView, Source = sSource, Path = sCardSet};
end

return Session;
