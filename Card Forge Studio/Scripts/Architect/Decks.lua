--[[!
@fqxn CFS.Architect.Decks
@desc Per-game deck, booster and sideboard recipes. Saved set IDs and card names survive row reordering. A build produces new physical CoG cards.
!]]
local Base64 = require("Plugins.LuaEx.lib.base64");
local Decks = {types = {"Deck","Booster Pack","Sideboard"}};

local Overlays = require("PrintOverlays");
local tProfiles;

--[[!
@fqxn CFS.Architect.Decks.profiles
@desc Indexes cut outlines independently of the source card dimensions. Default leaves the full rectangle visible.
!]]
function Decks.profiles()
    if (tProfiles) then return tProfiles; end
    local tDefault = {id="",label="Default (uncut rectangle)"};
    tProfiles = {tDefault,[""]=tDefault};
    for _, tCategory in ipairs(Overlays.load()) do
        for _, p in ipairs(tCategory.Profiles) do
            local t = {id=p.ID,label=tCategory.Name.." / "..p.Name,profile=p};
            tProfiles[#tProfiles+1],tProfiles[p.ID] = t,t;
        end
    end
    return tProfiles;
end

--[[!
@fqxn CFS.Architect.Decks.format
@desc Resolves only the cut shape. A missing profile leaves the recipe reference intact.
!]]
function Decks.format(tDeck)
    return Decks.profiles()[tDeck and tDeck.profile or ""];
end

--[[!
@fqxn CFS.Architect.Decks.size
@desc Uses the largest source card by area at 300 DPI. Square sets do not determine the deck orientation.
!]]
function Decks.size(tDeck, sExtra)
    if (not tDeck) then return 160,224; end
    local oGame = ProcSys.GetActiveGame();
    local nWidth,nHeight = 0,0;
    local sOrientation;
    local tSeen = {};
    for i = 1,#tDeck.rules+(sExtra and 1 or 0) do
        local id = tDeck.rules[i] and tDeck.rules[i].id or sExtra;
        if (not tSeen[id]) then
            tSeen[id] = true;
            local oSet = oGame and oGame.GetCardSet(id);
            if (not oSet) then return nil,nil,"Missing source card set."; end
            local w,h = oSet.GetCardWidth(),oSet.GetCardHeight();
            if (w ~= h) then
                local s = w > h and "landscape" or "portrait";
                if (sOrientation and sOrientation ~= s) then
                    return nil,nil,"Cannot mix portrait and landscape cards in one deck. Square cards work with either.";
                end
                sOrientation = s;
            end
            if (w*h > nWidth*nHeight) then nWidth,nHeight = w,h; end
        end
    end
    if (nWidth == 0) then return nil,nil,"Add a card first."; end
    return math.max(1,math.floor(nWidth*64/300+0.5)),math.max(1,math.floor(nHeight*64/300+0.5));
end

--[[!
@fqxn CFS.Architect.Decks.catalog
@desc Reads saved Base Data for the active game without loading a set into the editor.
!]]
function Decks.catalog()
    local oGame = assert(ProcSys.GetActiveGame(), "Open a game first.");
    local Save = require("ProcSys.Save");
    local tCatalog = {};
    for _, oSet in ipairs(oGame.GetAllCardSets()) do
        local sID = oSet.GetUUID();
        local pRoot = assert(FS.CardSet.GetRoot(oGame.GetUUID(),sID), "Missing set folder.");
        local pColumns = pRoot.."/"..FILESPEC_CARDSET_COLUMNS.Full;
        Save.checkPending(pColumns);
        local tRows, tHeaders = ProcSys.ReadBaseData(pRoot.."/"..FILESPEC_CARDSET_DATA.Full);
        Save.checkPending(pColumns);
        require("ProcSys.CSV").syncColumns(tHeaders);
        local sKey = tHeaders[1];
        for _, s in ipairs(tHeaders) do
            if (s:upper() == "NAME") then sKey = s; break; end
        end
        local tSet = {name=oSet.GetName(), id=sID, rows=tRows, headers=tHeaders, key=sKey};
        tCatalog[#tCatalog+1], tCatalog[sID] = tSet, tSet;
    end
    return tCatalog;
end

--[[!
@fqxn CFS.Architect.Decks.pool
@desc Filters one saved set by exact column value. Empty column means the whole set.
!]]
function Decks.pool(tSet, sColumn, sValue)
    local tPool = {};
    for _, tRow in ipairs(tSet.rows) do
        local sName = tRow[tSet.key];
        if (sName and sName:find("%S") and (sColumn == "" or tRow[sColumn] == sValue)) then
            tPool[#tPool+1] = tRow;
        end
    end
    return tPool;
end

--[[!
@fqxn CFS.Architect.Decks.build
@desc Resolves the recipe in order, sampling without replacement per random line unless repeats are enabled. Returns the CoG deck and source rows by card instance.
!]]
function Decks.build(tDeck, tCatalog)
    local tCards, tSources = {}, {};
    for _, t in ipairs(tDeck.rules) do
        local tSet = assert(tCatalog[t.id], "Missing card set for "..t.label);
        local bFixed = t.mode == "Card";
        local tPool = Decks.pool(tSet,bFixed and tSet.key or t.column,t.value);
        assert(#tPool > 0, "No matching cards for "..t.label);
        assert(not bFixed or #tPool == 1, "Ambiguous card name in "..tSet.name..": "..t.value);
        assert(t.mode ~= "Random" or #tPool >= t.count, "Too few distinct rows for "..t.label);
        for j = 1, t.count do
            local k = bFixed and 1 or math.random(1,#tPool);
            local tRow = tPool[k];
            local oCard = CoG.BaseCard(tRow[tSet.key],tSet.name);
            tCards[#tCards+1] = oCard;
            tSources[oCard] = {set=tSet.id, row=tRow};
            if (t.mode == "Random") then
                tPool[k] = tPool[#tPool];
                tPool[#tPool] = nil;
            end
        end
    end
    return CoG.BaseDeck(tCards), tSources;
end

--[[!
@fqxn CFS.Architect.Decks.encode
@desc Encodes definitions and placement links into a delimiter-safe suffix without executing game text.
!]]
function Decks.encode(tDecks, tZones, tNames, tLinks, tDisplay)
    local tData = {};
    for i, t in ipairs(tDecks) do
        tData[#tData+1] = "D,"..t.kind..","..Base64.enc(t.name)
            ..(t.profile and t.profile ~= "" and ","..Base64.enc(t.profile) or "");
        for _, r in ipairs(t.rules) do
            tData[#tData+1] = table.concat({"R",r.mode,r.count,Base64.enc(r.id),Base64.enc(r.column),
                Base64.enc(r.value),Base64.enc(r.label)},",");
        end
    end
    local tIds = {};
    for i, o in ipairs(tZones) do tIds[o] = i; end
    for i, o in ipairs(tZones) do
        if (o.getName() ~= tNames[i] or tLinks[o]) then
            tData[#tData+1] = table.concat({"N",i,tLinks[o] or 0,Base64.enc(o.getName())},",");
        end
        local v = tDisplay[o];
        if (v and (v.discard or v.up)) then
            tData[#tData+1] = table.concat({"V",i,v.discard and 1 or 0,v.up and 1 or 0},",");
        end
        if (v and next(v.sources)) then
            local tIdsAllowed = {};
            for source in pairs(v.sources) do
                tIdsAllowed[#tIdsAllowed+1] = assert(tIds[source], "Missing discard source.");
            end
            table.sort(tIdsAllowed);
            tData[#tData+1] = "S,"..i..","..table.concat(tIdsAllowed,",");
        end
    end
    return #tData > 0 and "|Build,"..table.concat(tData,";") or "";
end

--[[!
@fqxn CFS.Architect.Decks.decode
@desc Restores recipe lines and validates references against the placements of this layout.
!]]
function Decks.decode(sData, tDecks, tZones, tKinds, tLinks, tDisplay)
    for s in sData:gmatch("[^;]+") do
        local t = {};
        for v in (s..","):gmatch("([^,]*),") do t[#t+1] = v; end
        if (t[1] == "D") then
            assert(t[2] == "Deck" or t[2] == "Booster Pack" or t[2] == "Sideboard", "Invalid deck type.");
            tDecks[#tDecks+1] = {kind=t[2],name=Base64.dec(t[3]),profile=t[4] and Base64.dec(t[4]) or "",rules={}};
        elseif (t[1] == "R") then
            local a = tDecks[#tDecks].rules;
            local n = tonumber(t[3]);
            assert(n and n%1 == 0 and n >= 1 and n <= 999 and (t[2] == "Card" or t[2] == "Random" or t[2] == "Repeat"), "Invalid recipe line.");
            a[#a+1] = {mode=t[2],count=n,id=Base64.dec(t[4]),column=Base64.dec(t[5]),value=Base64.dec(t[6]),label=Base64.dec(t[7])};
        elseif (t[1] == "S") then
            local target = tZones[tonumber(t[2])];
            local v = assert(tDisplay[target], "Missing discard destination.");
            for j = 3,#t do
                local source = tZones[tonumber(t[j])];
                assert(tDisplay[source] and source ~= target, "Invalid discard source.");
                v.sources[source] = true;
            end
        elseif (t[1] == "V") then
            local v = assert(tDisplay[tZones[tonumber(t[2])]], "Missing deck placement.");
            v.discard, v.up = t[3] == "1", t[4] == "1";
        elseif (t[1] == "N") then
            local o = assert(tZones[tonumber(t[2])], "Missing placement.");
            local n = tonumber(t[3]);
            o.setName(Base64.dec(t[4]));
            if (n ~= 0) then
                assert(tKinds[o] == "Deck" and tDecks[n], "Missing deck assignment.");
                tLinks[o] = n;
            end
        else
            error("Invalid Architect definition.");
        end
    end
end

return Decks;
