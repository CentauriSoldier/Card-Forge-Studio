--[[!
@fqxn CFS.Architect.Rules
@desc Author card rules and check mapped Base Data without executing supplied Lua.
!]]
local Resolver = require("Architect.Resolver");
local Codec = require("Plugins.LuaEx.lib.base64");
local Rules = {};
Rules.options = {
    Direction={"Right","Down","Left","Up","Overlay"},
    Layer={"Above","Behind"}, Stack={"Off","Any","Matching","Custom"},
    Flow={"Rows","Columns"}, Border={"None","Gold","Silver","Copper"},
    Guide={"Visible","Hidden","Dragging"},
};

-- Only explicit overrides are stored. A missing card setting follows the destination.
function Rules.presentation(t)
    local out = {};
    for key,value in pairs(t) do
        local list = Rules.options[key];
        if (list) then
            for _,v in ipairs(list) do if (v==value) then out[key]=v; break; end end
            assert(out[key],"Invalid "..key);
        elseif (key=="Incoming" or key=="TargetFilter") then
            assert(type(value)=="string" and value:find("%S"),"Invalid stack filter.");
            out[key]=value;
        elseif (key=="Spacing" or key=="Capacity") then
            assert(type(value)=="number" and math.tointeger(value) and value>=0 and
                value<=(key=="Spacing" and 100 or 1000000),"Invalid "..key);
            out[key] = value;
        else error("Unknown layout setting: "..key); end
    end
    return out;
end

function Rules.detail(rules,set,name,create)
    for _,v in ipairs(rules.Details) do
        if (v.Set==set and v.Card==name) then return v; end
    end
    if (create) then
        local v = {Set=set,Card=name,Style={},Overrides={}};
        table.insert(rules.Details,v);
        return v;
    end
end

function Rules.mapID(map)
    return table.concat({map.Event,map.Ability,map.Args},"\31");
end
Rules.groups = {"Events", "Abilities", "Cards", "Mappings", "Resolvers", "Settings"};
local tBuilt = {
    OnCreate="A card instance is created.", OnSetup="The card is prepared for play.",
    OnDraw="A player draws the card.", OnPlay="A play is declared. Select targets before responses.",
    OnDiscard="The card enters a discard pile.", OnDestroyed="The card was actually destroyed.",
    OnReturnToHand="The card returns to a hand.", OnReturnToDeck="The card returns to a deck.",
    OnTap="Orientation changes between eight positions, in steps of 45 degrees.",
    OnFlipHOR="The card flips horizontally.", OnFlipVER="The card flips vertically.",
    OnReveal="The card becomes visible.", OnHide="The card becomes hidden.",
    OnSelect="The card is selected.", OnMove="The card changes location.",
    OnEnterPlay="The card enters play.", OnLeavePlay="The card leaves play.",
    OnShuffle="The card is shuffled into a pile.", OnPlace="The card is placed.",
    OnRemove="The card is removed.", OnTurnStart="A turn starts.", OnTurnEnd="A turn ends.",
    OnRoundStart="A round starts.", OnRoundEnd="A round ends.", OnPhaseStart="A phase starts.",
    OnPhaseEnd="A phase ends.", OnCancelled="A pending action is cancelled.",
};
local tReserved = {};
for sName in ("BeforePlace BeforeRemove BeforeDraw BeforeShuffle BeforeSearch OnSearch OnEmpty OnFull BeforeSelect BeforeDiscard BeforeRoll OnRoll BeforePoolRoll OnRerollRequired OnRollComplete OnRollCancelled OnReturnToPool Default"):gmatch("%S+") do
    tReserved[sName] = true;
end
local tScope = {"This card", "Controller", "Other cards", "Any card"};
local tZones = {"Anywhere", "In play", "Hand", "Deck", "Discard", "Out of game"};
local tTurns = {"Any turn", "Controller turn", "Other turns"};
local tTargets = {"None", "Self", "Card", "Player", "Zone", "Pending action"};
local function inherit(tValues)
    local t = {"Inherit"};
    for _, s in ipairs(tValues) do t[#t+1] = s; end
    return t;
end
local tPolicy = {
    {"Scope","Listen to",tScope}, {"Zone","Active zone",tZones}, {"Turn","Active during",tTurns},
    {"Target","Target",tTargets}, {"Responses","Responses",{"Default","Allow","Block"}},
    {"Cancel","Can cancel",{"Yes","No"}}, {"Limit","Use limit",{"Unlimited","Per turn","Per round","Per game","Cooldown"}},
};
local tSignature = {
    {"Name","Name"}, {"Description","Description"},
    {"Params","Parameters",nil,"Comma separated. Example: amount:number, bonus:number=0, ..."},
    {"Returns","Returns",nil,"Optional return names and types. Example: success:boolean"},
};
Rules.fields = {
    Events={}, Abilities={},
    Cards={{"Set","Card set","Sets"},{"Card","Card","Names"},{"Event","Event","Events"},
        {"Ability","Ability","Abilities"},{"Args","Ability arguments",nil,"Comma separated values in parameter order. Use $name for an event input."}},
    Mappings={{"Set","Card set","Sets"},{"Event","Event column","Columns"},{"Ability","Ability column","Columns"},
        {"Args","Argument columns",nil,"Column names in ability parameter order, separated by commas. Leave blank for no arguments."}},
    Resolvers={{"Name","Name"},{"Mode","Mode",{"Stack","Queue"}},{"Parent","Parent","Parents"},
        {"Resolve","Resolve",{"Default","Manual","Automatic","After passes"}},
        {"Responses","Responses",{"Default","Allow","Block"}},{"Priority","Priority",{"Seat order","Controller first","Designer"}},
        {"Visibility","Visibility",{"Existing access","Controller only","Public"}},
        {"Invalid","Invalid target",{"Reject","Skip target","Reselect"}},
        {"Failure","On error",{"Stop and log","Skip and log"}},
        {"Ties","Order ties",{"Host then seat","Seat order","Designer"}}},
    Settings={{"Chain","Chain limit",nil,"Maximum actions across branches and nested resolvers. Enter a positive whole number."},
        {"Pending","On save",{"Preserve pending","Require empty"}},
        {"History","Event history",{"Errors","Full trace"}}},
};
for _, tField in ipairs(tSignature) do
    table.insert(Rules.fields.Events,tField);
    table.insert(Rules.fields.Abilities,tField);
end
for _, tField in ipairs(tPolicy) do
    table.insert(Rules.fields.Events,tField);
    table.insert(Rules.fields.Cards,{tField[1], tField[2], inherit(tField[3])});
end
for _, sGroup in ipairs({"Events","Cards"}) do
    local t = Rules.fields[sGroup];
    t[#t+1] = {"Uses","Uses / cooldown",nil,"Positive number of uses or turns for a cooldown."};
    t[#t+1] = {"Resolver","Delivery","Delivery"};
    t[#t+1] = {"Condition","Condition",nil,"Optional Lua expression checked for syntax only."};
    t[#t+1] = {"Destination","Move to","Destinations","Optional layout destination. If the object changes, select it again."};
end

--[[!
@fqxn CFS.Architect.Rules.row
@desc Create one definition or assignment with the defaults used by the editor.
@param string sGroup Group name.
@param string sName Optional definition name.
@ret table tRow New row.
!]]
function Rules.row(sGroup, sName)
    local tRow = {};
    for _, t in ipairs(Rules.fields[sGroup]) do
        tRow[t[1]] = type(t[3]) == "table" and t[3][1] or "";
    end
    if (tRow.Name) then tRow.Name = sName or ""; end
    if (tRow.Uses) then tRow.Uses = "1"; end
    if (sGroup == "Settings") then tRow.Chain = "50"; end
    if (sGroup == "Events") then
        tRow.Resolver = "Primary";
        if (tBuilt[sName]) then
            tRow.Description = tBuilt[sName];
            tRow.Params = sName == "OnTap" and "other:card, previous:number, current:number" or "other:card";
        end
    elseif (sGroup == "Cards") then
        tRow.Event, tRow.Resolver = "OnPlay", "Inherit";
    end
    if (tRow.Condition or sGroup == "Abilities") then tRow.Code = ""; end
    return tRow;
end

function Rules.fixed(sGroup, tRow)
    return sGroup == "Settings" or sGroup == "Events" and tBuilt[tRow.Name] ~= nil
        or sGroup == "Resolvers" and tRow.Name == "Primary";
end

--[[!
@fqxn CFS.Architect.Rules.decode
@desc Restore editor drafts from bounded data records. Built-in events always exist.
@param table tSaved Optional packed rules.
@ret table tRules Editable definitions.
!]]
function Rules.decode(tSaved)
    local tRules, tSeen = {}, {};
    for _, sGroup in ipairs(Rules.groups) do
        local tList = {};
        tRules[sGroup] = tList;
        for i, tRecord in ipairs(tSaved and tSaved[1][sGroup] or {}) do
            local tRow = Rules.row(sGroup);
            for _, tPair in ipairs(tRecord.Fields) do tRow[tPair.Key] = tPair.Value; end
            if (sGroup=="Events" and tBuilt[tRow.Name]) then
                tRow.Params = tRow.Params:gsub("^oCard:card","other:card");
            end
            if (tRecord.Body) then
                local tParts = {};
                for j,tPart in ipairs(tRecord.Body) do tParts[j] = tPart.Base64; end
                tRow.Code = Codec.dec(table.concat(tParts));
            end
            tList[i] = tRow;
            if (sGroup == "Events") then tSeen[tRow.Name] = true; end
        end
    end
    tRules.Details = {};
    for _,v in ipairs(tSaved and tSaved[1].Details or {}) do
        local item = Rules.detail(tRules,v.Set,v.Card,true);
        item.Style = Rules.presentation(v.Style[1]);
        for _,o in ipairs(v.Overrides) do
            item.Overrides[o.ID] = {Event=o.Event,Ability=o.Ability,Args=o.Args};
        end
    end
    local tNames = {};
    for sName in pairs(tBuilt) do if (not tSeen[sName]) then tNames[#tNames+1] = sName; end end
    table.sort(tNames);
    for _, sName in ipairs(tNames) do table.insert(tRules.Events, Rules.row("Events",sName)); end
    if (#tRules.Resolvers == 0) then tRules.Resolvers[1] = Rules.row("Resolvers","Primary"); end
    if (#tRules.Settings == 0) then tRules.Settings[1] = Rules.row("Settings"); end
    return tRules;
end

--[[!
@fqxn CFS.Architect.Rules.encode
@desc Pack code as Base64 chunks within the layout reader's field and string limits.
@param table tRules Editor draft.
@ret table tSaved Layout records.
!]]
function Rules.encode(tRules)
    local tData = {};
    for _, sGroup in ipairs(Rules.groups) do
        tData[sGroup] = {};
        for i, tRow in ipairs(tRules[sGroup]) do
            local tRecord = {Fields={}};
            for _, tField in ipairs(Rules.fields[sGroup]) do
                local sKey = tField[1];
                table.insert(tRecord.Fields, {Key=sKey, Value=tRow[sKey]});
            end
            if (tRow.Code and tRow.Code ~= "") then
                local sText = Codec.enc(tRow.Code);
                tRecord.Body = {};
                for j = 1, #sText, 4096 do table.insert(tRecord.Body,{Base64=sText:sub(j,j+4095)}); end
            end
            tData[sGroup][i] = tRecord;
        end
    end
    for _,item in ipairs(tRules.Details or {}) do
        if (next(item.Style) or next(item.Overrides)) then
            local list = {};
            for id,o in pairs(item.Overrides) do
                list[#list+1] = {ID=id,Event=o.Event,Ability=o.Ability,Args=o.Args};
            end
            table.sort(list,function(a,b) return a.ID<b.ID; end);
            tData.Details = tData.Details or {};
            table.insert(tData.Details,{Set=item.Set,Card=item.Card,Style={Rules.presentation(item.Style)},Overrides=list});
        end
    end
    return {tData};
end

local function split(sText)
    local tValues = {};
    if (sText:find("%S")) then
        for sValue in (sText..","):gmatch("(.-),") do tValues[#tValues+1] = sValue:trim(); end
    end
    return tValues;
end
function Rules.mapped(map,row)
    local args = {};
    for i,s in ipairs(split(map.Args)) do args[i]=tostring(row[s] or ""):trim(); end
    while #args>0 and args[#args]=="" do table.remove(args); end
    return {Event=(row[map.Event] or ""):trim(),Ability=(row[map.Ability] or ""):trim(),Args=table.concat(args,", ")};
end
local function identifier(s)
    return s:match("^[%a_][%w_]*$") and load("local "..s,"=name","t",{});
end
local function literal(sValue, sType)
    if (sType == "number") then return tonumber(sValue) ~= nil; end
    if (sType == "integer") then return math.tointeger(sValue) ~= nil; end
    if (sType == "boolean") then return sValue == "true" or sValue == "false"; end
    return sType == "string" or sType == "any";
end

--[[!
@fqxn CFS.Architect.Rules.signature
@desc Parse parameter names, types, optional defaults and a final variadic tail.
@param string sParams Comma-separated declaration.
@ret table tNames Lua parameter names.
@ret table tTypes Types by name.
@ret table tDefaults Optional literal defaults.
!]]
function Rules.signature(sParams)
    local tNames, tTypes, tDefaults = {}, {}, {};
    local bOptional = false;
    for _, s in ipairs(split(sParams)) do
        assert(not tTypes["..."], "Varargs must be last.");
        if (s == "...") then
            tTypes[s] = "any";
            tNames[#tNames+1] = s;
        else
            local sHead, sDefault = s:match("^([^=]+)=(.*)$");
            local sName, sType = (sHead or s):match("^%s*([%w_]+)%s*:%s*([%a]+)%s*$");
            if (not sName) then sName, sType = (sHead or s):trim(), "any"; end
            assert(identifier(sName) and not tTypes[sName], "Invalid or repeated parameter: "..sName);
            assert((" any number integer boolean string card player zone table action "):find(" "..sType.." ",1,true),
                "Unknown type: "..sType);
            if (sDefault) then
                sDefault = sDefault:trim();
                assert(literal(sDefault,sType), "Invalid default for "..sName);
                tDefaults[sName], bOptional = sDefault, true;
            else
                assert(not bOptional, "Required parameters must precede optional ones.");
            end
            tNames[#tNames+1], tTypes[sName] = sName, sType;
        end
    end
    return tNames, tTypes, tDefaults;
end

-- The receiver is supplied by the host, outside the editable event payload.
function Rules.eventSignature(params)
    local names,types,defaults=Rules.signature(params);
    assert(not types.this,"this is supplied by the event owner.");
    table.insert(names,1,"this");
    types.this="card";
    return names,types,defaults;
end

local function checkCode(tRow, tNames)
    local sHeader = "return function("..table.concat(tNames,", ")..")\n";
    if (tRow.Condition and tRow.Condition:find("%S")) then
        assert(load(sHeader.."return ("..tRow.Condition..")\nend", "=condition", "t", {}));
    end
    if (tRow.Code) then assert(load(sHeader..tRow.Code.."\nend","=handler","t",{})); end
    if (tRow.Uses) then assert((math.tointeger(tRow.Uses) or 0) > 0, "Enter a positive usage limit."); end
end

local function arguments(tAbility, tArgs, tInputs)
    local tNames, tTypes, tDefaults = Rules.signature(tAbility.Params);
    for i, sName in ipairs(tNames) do
        if (sName ~= "...") then
            assert((tArgs[i] and tArgs[i] ~= "") or tDefaults[sName], "Missing argument "..sName);
        end
    end
    for i, sValue in ipairs(tArgs) do
        local sName = tNames[i] or (tTypes["..."] and "...");
        assert(sName, "Too many arguments for "..tAbility.Name);
        local sType = tTypes[sName];
        if (sValue:sub(1,1) == "$") then
            local sInput = assert(tInputs[sValue:sub(2)], "Unknown event input "..sValue);
            assert(sInput == sType or sInput == "any" or sType == "any" or sType == "number" and sInput == "integer",
                "Wrong input type for "..sName);
        else
            assert((sValue == "" and tDefaults[sName]) or literal(sValue,sType), "Expected "..sType.." for "..sName);
        end
    end
end

--[[!
@fqxn CFS.Architect.Rules.check
@desc Check definitions, card identities, links, Lua syntax and explicit column mappings.
    Returns diagnostics and the effective ordered bindings. No user Lua runs.
@param table tRules Editor draft.
@param table tCatalog Saved card sets in this session.
@param table tLayout Optional layout for checking references from object scripts.
@ret table tErrors Actionable diagnostics.
@ret table tBindings Manual rows followed by matching column mappings.
!]]
function Rules.check(tRules, tCatalog, tLayout)
    local tErrors, tBindings, tEvents, tAbilities, tSets, tResolvers = {}, {}, {}, {}, {}, {};
    local tDestinations = {[""]=true};
    if (tLayout) then
        for _, t in ipairs(tLayout.events.objects(tLayout.areas)) do tDestinations[t.label] = true; end
    end
    local function check(sWhere, fCheck)
        local bOK, sError = pcall(fCheck);
        if (not bOK) then tErrors[#tErrors+1] = sWhere.." - "..tostring(sError):gsub("^.-%.lua:%d+: ",""); end
    end
    check("Resolvers",function() tResolvers = Resolver.check(tRules.Resolvers); end);
    local nLimit = math.tointeger(tRules.Settings[1].Chain);
    if (not nLimit or nLimit < 1) then tErrors[#tErrors+1] = "Chain limit must be a positive integer."; end
    for _, tSet in ipairs(tCatalog) do
        local tInfo = {set=tSet, headers={}, names={}};
        tSets[tSet.id] = tInfo;
        for _, sHeader in ipairs(tSet.headers) do tInfo.headers[sHeader] = true; end
        for _, tCard in ipairs(tSet.rows) do
            local sName = tCard[tSet.key] or "";
            tInfo.names[sName] = (tInfo.names[sName] or 0)+1;
        end
    end
    for _, sGroup in ipairs(Rules.groups) do
        for i, tRow in ipairs(tRules[sGroup]) do
            check(sGroup.." "..i,function()
                for _, tField in ipairs(Rules.fields[sGroup]) do
                    local s = tRow[tField[1]];
                    assert(type(s) == "string" and #s <= 4096, "Invalid or oversized "..tField[2]);
                    if (type(tField[3]) == "table") then
                        local bFound = false;
                        for _, sChoice in ipairs(tField[3]) do if (s == sChoice) then bFound = true; end end
                        assert(bFound,"Invalid "..tField[2]);
                    end
                end
                if (tRow.Destination) then
                    assert(tDestinations[tRow.Destination], "Missing destination: "..tRow.Destination..". Select Move to again.");
                end
                if (sGroup == "Events" or sGroup == "Abilities") then
                    local sName = tRow.Name;
                    assert(identifier(sName) and not tReserved[sName] and not tEvents[sName] and not tAbilities[sName],
                        "Invalid, reserved or duplicate name: "..sName);
                    local signature = sGroup=="Events" and Rules.eventSignature or Rules.signature;
                    local tNames = signature(tRow.Params);
                    Rules.signature(tRow.Returns);
                    checkCode(tRow,tNames);
                    if (sGroup == "Events") then
                        assert(tRow.Resolver == "Immediate" or tResolvers[tRow.Resolver],"Unknown resolver: "..tRow.Resolver);
                        tEvents[sName] = tRow;
                    else tAbilities[sName] = tRow; end
                end
            end);
        end
    end
    if (tLayout and tLayout.events and tLayout.rules.saved) then
        for _, tEvent in ipairs(Rules.decode(tLayout.rules.saved).Events) do
            local sName = tEvent.Name;
            if (not tEvents[sName] and not tBuilt[sName]) then
                check(sName,function()
                    assert(not tLayout.events.orders()[sName],"Reset its custom Event Order first.");
                    for _, t in ipairs(tLayout.events.objects(tLayout.areas)) do
                        assert(not tLayout.events.handlers(t.object)[sName],"Clear the handler on "..t.label.." first.");
                    end
                end);
            end
        end
    end
    local function bind(tRow, tArgs, sOrigin)
        local tInfo = assert(tSets[tRow.Set],"Missing card set. Select a replacement.");
        assert(tRow.Card:find("%S") and tInfo.names[tRow.Card] == 1, "Missing or ambiguous card: "..tRow.Card..". Select a replacement.");
        local tEvent = assert(tEvents[tRow.Event],"Unknown event: "..tRow.Event);
        local tNames,tTypes = Rules.eventSignature(tEvent.Params);
        local tEffective = {};
        for k,v in pairs(tRow) do tEffective[k] = v == "Inherit" and tEvent[k] or v; end
        if (tRow.Limit == "Inherit") then tEffective.Uses = tEvent.Uses; end
        if (tRow.Destination == "") then tEffective.Destination = tEvent.Destination; end
        if (tEffective.Destination ~= "") then
            assert(tDestinations[tEffective.Destination],"Missing destination: "..tEffective.Destination);
        end
        assert(tEffective.Resolver == "Immediate" or tResolvers[tEffective.Resolver],"Unknown resolver: "..tEffective.Resolver);
        if (tRow.Ability ~= "") then
            arguments(assert(tAbilities[tRow.Ability],"Unknown ability: "..tRow.Ability),tArgs,tTypes);
        else
            assert(#tArgs == 0,"Arguments need an ability.");
        end
        checkCode(tRow,tNames);
        tEffective.Origin, tEffective.Arguments = sOrigin, tArgs;
        tEffective.Label = tInfo.set.name.." / "..tRow.Card.." / "..tRow.Event.." / "
            ..(tRow.Ability ~= "" and tRow.Ability or "Card handler").." ("..table.concat(tArgs,", ")..")"
            ..(tEffective.Destination ~= "" and "  ->  "..tEffective.Destination or "");
        tBindings[#tBindings+1] = tEffective;
    end
    for i,tRow in ipairs(tRules.Cards) do
        local sWhere = "Cards "..i.." / "..tRow.Card;
        check(sWhere,function() bind(tRow,split(tRow.Args),sWhere); end);
    end
    for _,item in ipairs(tRules.Details or {}) do
        if (next(item.Style) or next(item.Overrides)) then
            check(item.Card,function()
                assert(tSets[item.Set] and tSets[item.Set].names[item.Card]==1,"Missing or ambiguous card override.");
                for id in pairs(item.Overrides) do
                    local count = 0;
                    for _,map in ipairs(tRules.Mappings) do
                        if (map.Set==item.Set and Rules.mapID(map)==id) then count=count+1; end
                    end
                    assert(count==1,"Restore the column override before removing or changing its mapping.");
                end
            end);
        end
    end
    for i,tMap in ipairs(tRules.Mappings) do
        local sWhere = "Mapping "..i;
        check(sWhere,function()
            local tInfo = assert(tSets[tMap.Set],"Select an available card set.");
            local tColumns = split(tMap.Args);
            for _, sColumn in ipairs({tMap.Event,tMap.Ability,table.unpack(tColumns)}) do
                assert(tInfo.headers[sColumn],"Unknown column: "..sColumn);
            end
            for j,tCard in ipairs(tInfo.set.rows) do
                local sRow = sWhere.." / "..tInfo.set.name.." / row "..j.." / "..(tCard[tInfo.set.key] or "");
                check(sRow,function()
                    local tRow, tArgs = Rules.row("Cards"), {};
                    tRow.Set, tRow.Card = tMap.Set, tCard[tInfo.set.key] or "";
                    local item = Rules.detail(tRules,tMap.Set,tRow.Card);
                    local override = item and item.Overrides[Rules.mapID(tMap)];
                    local values = Rules.mapped(tMap,tCard);
                    for k,v in pairs(override or {}) do values[k]=v; end
                    tRow.Event,tRow.Ability,tArgs = values.Event,values.Ability,split(values.Args);
                    if (tRow.Event == "" and tRow.Ability == "" and #tArgs == 0) then return; end
                    assert(tRow.Ability ~= "", "Missing ability.");
                    bind(tRow,tArgs,sRow);
                end);
            end
        end);
    end
    return tErrors, tBindings;
end

--[[!
@fqxn CFS.Architect.Rules.complete
@desc Add designer signatures to an editor's private suggestion list.
@param table tSource Editor documentation and completion entries.
@param table tRules Current rules.
!]]
function Rules.complete(tSource, tRules)
    for _, sGroup in ipairs({"Events","Abilities"}) do
        for _, tRow in ipairs(tRules[sGroup]) do
            local sName = tRow.Name;
            local bOK, tNames = pcall(sGroup=="Events" and Rules.eventSignature or Rules.signature,tRow.Params);
            if (bOK and identifier(sName) and not tSource.docs[sName]) then
                tSource.items[#tSource.items+1] = {name=sName,kind="function"};
                local details=split(tRow.Params);
                if (sGroup=="Events") then table.insert(details,1,"this:card"); end
                tSource.docs[sName] = {kind="function", description=tRow.Description, parameters=tNames,
                    parameterDetails=details, returns=split(tRow.Returns)};
            end
        end
    end
end

return Rules;
