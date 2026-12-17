--[[!
@fqxn CFS.Architect.GameEnv
@desc Shared gameplay globals for Architect and Engine. Requires LuaEx and CoG.
    No active game, card set, drawing context or editor is required.
!]]
local API = require("Architect.API");
local GameEnv = {};
local tLibraries = setmetatable({}, {__mode="k"});
local RNG = CoG.RNG;

--[[!
@fqxn CFS.Architect.GameEnv.create
@desc Builds a fresh read-only environment for text chunks. Scripts can use local
    variables and mutable working tables. CoG draws use the host Lua random
    stream. No seed control, file loader or host globals are published.
@ret table tEnv Gameplay globals for one session.
@ret function fUpdate Host-only updater for additional session globals.
!]]
function GameEnv.create()
    local tBuiltIns = table.readonly({
        [API.namespace] = API.create(),
        assert      = assert,
        error       = error,
        ipairs      = ipairs,
        pairs       = pairs,
        pcall       = pcall,
        select      = select,
        tonumber    = tonumber,
        tostring    = tostring,
        type        = rawtype,
        xpcall      = xpcall,

        math = {
            abs         = math.abs,
            ceil        = math.ceil,
            clamp       = math.clamp,
            floor       = math.floor,
            fmod        = math.fmod,
            huge        = math.huge,
            iseven      = math.iseven,
            isinteger   = math.isinteger,
            isodd       = math.isodd,
            max         = math.max,
            min         = math.min,
            modf        = math.modf,
            pi          = math.pi,
            sqrt        = math.sqrt,
            sum         = math.sum,
            tointeger   = math.tointeger,
            type        = math.type,
        },

        RNG = {
            binary          = RNG.binary,
            bipolar         = RNG.bipolar,
            boolean         = RNG.boolean,
            choice          = RNG.choice,
            multiChoice     = RNG.multiChoice,
            percent         = RNG.percent,
            pick            = RNG.pick,
            randomx         = RNG.randomx,
            rollCheck       = RNG.rollCheck,
            rollDice        = RNG.rollDice,
            rollPercentage  = RNG.rollPercentage,
        },

        string = {
            byte        = string.byte,
            cap         = string.cap,
            capall      = string.capall,
            char        = string.char,
            collapse    = string.collapse,
            find        = string.find,
            format      = string.format,
            gmatch      = string.gmatch,
            gsub        = string.gsub,
            isempty     = string.isempty,
            isnumeric   = string.isnumeric,
            len         = string.len,
            lower       = string.lower,
            match       = string.match,
            rep         = string.rep,
            reverse     = string.reverse,
            sub         = string.sub,
            totable     = string.totable,
            trim        = string.trim,
            trimleft    = string.trimleft,
            trimright   = string.trimright,
            upper       = string.upper,
        },

        table = {
            concat  = table.concat,
            insert  = table.insert,
            move    = table.move,
            pack    = table.pack,
            remove  = table.remove,
            sort    = table.sort,
            unpack  = table.unpack,
        },
    });
    local tValues = {};

    --[[!
    @fqxn CFS.Architect.GameEnv.create.update
    @desc Publish trusted session values as a read-only snapshot. Replace whole
        fields by name or discard all previous additions before applying a batch.
        Existing scripts see changes on their next global lookup. Previously
        captured local references keep the old values.
    @param table tInput Named session fields.
    @param boolean bReplace Clear previous additions when true.
    !]]
    local function update(tInput, bReplace)
        assert(rawtype(tInput) == "table", "Expected game env values.");
        local tNext = {};
        if (not bReplace) then
            for sKey, vValue in pairs(tValues) do
                tNext[sKey] = vValue;
            end
        end
        for sKey, vValue in pairs(table.readonly(tInput)) do
            assert(rawtype(sKey) == "string" and sKey ~= "", "Expected a game env name.");
            assert(tBuiltIns[sKey] == nil and sKey ~= "_ENV", "Reserved game env name: "..sKey);
            tNext[sKey] = vValue;
        end
        tValues = tNext;
    end

    --[[!
    @fqxn CFS.Architect.GameEnv.create.lookup
    @desc Resolve session values and the fixed gameplay libraries.
    !]]
    local function lookup(_, sKey)
        local vValue = tBuiltIns[sKey];
        if (vValue ~= nil) then return vValue; end
        return tValues[sKey];
    end

    --[[!
    @fqxn CFS.Architect.GameEnv.create.denyWrite
    @desc Only the host may publish globals.
    !]]
    local function denyWrite()
        error("Cannot modify the game env.", 2);
    end

    local tEnv = setmetatable({}, {
        __index = lookup,
        __newindex = denyWrite,
        __metatable = false,
    });
    tLibraries[tEnv] = tBuiltIns;
    return tEnv, update;
end

--[[!
@fqxn CFS.Architect.GameEnv.getCompletionEntries
@pulsarlua function GameEnv.getCompletionEntries
@desc List the exposed libraries and documented gameplay methods. Never walk
    card rows, invoke script helpers or expose host operations to the editor.
@param table tEnv The current gameplay env.
@param table tDocs Documentation indexed by public name.
@ret table tItems Sorted names and types.
!]]
function GameEnv.getCompletionEntries(tEnv, tDocs)
    local tItems = {};
    --[[!
    @fqxn CFS.Architect.GameEnv.getCompletionEntries.add
    @desc Record a published symbol without keeping its value.
    @param string sName Qualified script name.
    @param any vValue Value whose Lua type is recorded.
    @ret void none No return value.
    !]]
    local function add(sName, vValue)
        tItems[#tItems+1] = {name=sName, kind=rawtype(vValue)};
    end
    for sName, vValue in pairs(assert(tLibraries[tEnv])) do
        add(sName, vValue);
        if (rawtype(vValue) == "table") then
            for sKey, vMember in pairs(vValue) do
                add(sName.."."..sKey, vMember);
            end
        end
    end
    for sName, tDoc in pairs(tDocs) do
        local sModule, sMethod = sName:match("^CFE%.([%w_]+)%.([%w_]+)$");
        local oModule = sModule and tEnv.CFE[sModule];
        if (oModule and tDoc.kind == "function") then
            local fMethod = oModule[sMethod];
            if (rawtype(fMethod) == "function") then add(sName, fMethod); end
        end
    end
    if (tEnv.Game) then
        add("Game", tEnv.Game);
        for sKey, vValue in pairs(tEnv.Game) do add("Game."..sKey, vValue); end
    end
    if (tEnv.CardSets) then add("CardSets", tEnv.CardSets); end
    table.sort(tItems, function(tLeft, tRight) return tLeft.name < tRight.name; end);
    return tItems;
end

return GameEnv;
