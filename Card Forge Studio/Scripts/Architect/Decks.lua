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
function Decks.catalog(fProgress)
    local oGame = assert(ProcSys.GetActiveGame(), "Open a game first.");
    local Save = require("ProcSys.Save");
    local tCatalog = {};
    local tSets = oGame.GetAllCardSets();
    for i, oSet in ipairs(tSets) do
        if (fProgress) then fProgress(i-1, #tSets, oSet.GetName()); end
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
    if (fProgress) then fProgress(#tSets, #tSets); end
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
@fqxn CFS.Architect.Decks.quantity
@desc Resolves an entire filtered set against the supplied catalog snapshot. Missing sets have no known count.
!]]
function Decks.quantity(tRule, tCatalog)
    if (tRule.count ~= "All") then return tRule.count; end
    local tSet = tCatalog and tCatalog[tRule.id];
    if (tSet) then return #Decks.pool(tSet,tRule.column,tRule.value); end
end

--[[!
@fqxn CFS.Architect.Decks.build
@desc Resolves the recipe in order, sampling without replacement per random line unless repeats are enabled. Returns the CoG deck and source rows by card instance.
!]]
function Decks.build(tDeck, tCatalog)
    assert(tDeck.kind ~= "Acceptance", "Acceptance recipes cannot create cards.");
    local tCards, tSources = {}, {};
    for _, t in ipairs(tDeck.rules) do
        local tSet = assert(tCatalog[t.id], "Missing card set for "..t.label);
        local bFixed = t.mode == "Card";
        local tPool = Decks.pool(tSet,bFixed and tSet.key or t.column,t.value);
        assert(#tPool > 0, "No matching cards for "..t.label);
        assert(not bFixed or #tPool == 1, "Ambiguous card name in "..tSet.name..": "..t.value);
        local nCount = t.count == "All" and #tPool or t.count;
        assert(t.mode ~= "Random" or #tPool >= nCount, "Too few distinct rows for "..t.label);
        for j = 1, nCount do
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
@desc Copies the allowed placement references in selection order. Recipe zero means unassigned.
!]]
function Decks.encode(oZone, tIds, tLinks, fExternal, tDecks)
    local nAcceptance = 0;
    if (oZone.getAcceptance()) then
        for i, oRecipe in ipairs(tDecks) do
            if (oZone.getAcceptance() == oRecipe) then nAcceptance = i; break; end
        end
        assert(nAcceptance > 0, "Unknown acceptance recipe.");
    end
    assert(not oZone.isDiscard() or not tLinks[oZone], "Discards start empty.");
    local tSources = {};
    for i, oSource in ipairs(oZone.sourceOrder()) do
        tSources[i] = tIds[oSource] and {Object = tIds[oSource]} or fExternal(oSource);
    end
    local tLink;
    if (oZone.isDiscard()) then
        local oDeck,bMatch,sSide,nGap = oZone.getLink();
        if (oDeck) then
            tLink = {Deck=assert(tIds[oDeck], "Missing linked deck."), Match=bMatch and 1 or 0, Side=sSide, Gap=nGap};
        end
    end
    return {{
        Recipe = tLinks[oZone] or 0,
        Acceptance = nAcceptance,
        Purpose = oZone.isDiscard() and oZone.getPurpose()~="Discard" and oZone.getPurpose() or nil,
        Facing = oZone.isFaceUp() and "Up" or "Down",
        Sources = tSources,
    }, tLink};
end

--[[!
@fqxn CFS.Architect.Decks.decode
@desc Resolves a placement after all objects exist so discard links can reference later decks.
!]]
function Decks.decode(oZone, tSettings, tDecks, tZones, tLinks, tDisplay, fHand)
    local tDeck = assert(tSettings[1], "Missing deck settings.");
    assert(tDeck.Role == nil and math.tointeger(tDeck.Acceptance), "This placement does not use the current Deck and Discard format. Game > Reset Architect clears all Architect data for this game.");
    if (oZone.isDiscard()) then oZone.setPurpose(tDeck.Purpose or "Discard"); end
    if (tDeck.Acceptance ~= 0) then
        oZone.setAcceptance(assert(tDecks[tDeck.Acceptance], "Missing acceptance recipe."));
    end
    assert(tDeck.Facing == "Up" or tDeck.Facing == "Down", "Invalid deck facing.");
    if (tDeck.Recipe ~= 0) then
        assert(not oZone.isDiscard(), "Discards start empty.");
        assert(tDecks[tDeck.Recipe] and tDecks[tDeck.Recipe].kind ~= "Acceptance", "Invalid starting recipe.");
        tLinks[oZone] = tDeck.Recipe;
    end
    if (oZone.isDiscard() and tSettings[2]) then
        local t = tSettings[2];
        oZone.setLink(assert(tZones[t.Deck], "Missing linked deck."), t.Match == 1, t.Side, t.Gap);
    end
    oZone.setDisplay(tDeck.Facing == "Up");
    for _, tSource in ipairs(tDeck.Sources) do
        local oSource;
        if (tSource.Profile) then
            oSource = fHand(tSource.Profile,tSource.Object);
        else
            oSource = tZones[tSource.Object];
            assert(tDisplay[oSource], "Missing discard source.");
        end
        oZone.setSource(oSource, true);
    end
    tDisplay[oZone] = oZone.getDisplay();
end

return Decks;
