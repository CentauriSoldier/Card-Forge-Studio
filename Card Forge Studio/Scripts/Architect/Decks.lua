--[[!
@fqxn CFS.Architect.Decks
@desc Per-game deck, booster and sideboard recipes. Saved set IDs and card names survive row reordering. A build produces new physical CoG cards.
!]]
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
@desc Copies the allowed placement references in layout order. Recipe zero means unassigned.
!]]
function Decks.encode(oZone, tIds, tLinks)
    local tSources = {};
    for oSource in pairs(oZone.getSources()) do
        tSources[#tSources + 1] = assert(tIds[oSource], "Missing discard source.");
    end
    table.sort(tSources);
    for i, nIndex in ipairs(tSources) do tSources[i] = {Object = nIndex}; end
    return {{
        Recipe = tLinks[oZone] or 0,
        Role = oZone.isDiscard() and "Discard" or "Draw",
        Facing = oZone.isFaceUp() and "Up" or "Down",
        Sources = tSources,
    }};
end

--[[!
@fqxn CFS.Architect.Decks.decode
@desc Resolves a placement after all objects exist so discard links can reference later decks.
!]]
function Decks.decode(oZone, tSettings, tDecks, tZones, tLinks, tDisplay)
    local tDeck = assert(tSettings[1], "Missing deck settings.");
    assert(tDeck.Role == "Discard" or tDeck.Role == "Draw", "Invalid deck role.");
    assert(tDeck.Facing == "Up" or tDeck.Facing == "Down", "Invalid deck facing.");
    if (tDeck.Recipe ~= 0) then
        assert(tDecks[tDeck.Recipe], "Missing deck recipe.");
        tLinks[oZone] = tDeck.Recipe;
    end
    oZone.setDisplay(tDeck.Role == "Discard", tDeck.Facing == "Up");
    for _, tSource in ipairs(tDeck.Sources) do
        local oSource = tZones[tSource.Object];
        assert(tDisplay[oSource], "Missing discard source.");
        oZone.setSource(oSource, true);
    end
    tDisplay[oZone] = oZone.getDisplay();
end

return Decks;
