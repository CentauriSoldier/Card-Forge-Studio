--[[!
@fqxn CFS.Architect.Layout
@desc Stores player profiles, player limits and shared deck recipes together in the selected game's Architect.lua. No game data is written until save.
!]]
local Layout = {};
local tMM = {D4=26,D6=16*math.sqrt(3),D8=25,D10=23,D12=24,D16=25,D20=26,D24=28,D100=45};

function Layout.dieSize(sKind)
    if (tMM[sKind]) then return math.floor(tMM[sKind]*64/(25.4*0.96)+0.5); end
end
local Decks = require("Architect.Decks");
local Storage = require("Architect.Storage");
require("CoG.load")();

--[[!
@fqxn CFS.Architect.Layout.create
@desc Binds editing operations to a player profile or the shared table.
!]]
local function create(oProfile, tObjects, tDecks, tGrid, tAreas)
    local oRoot = oProfile.getRoot();
    local tChildren = oRoot.getChildZones();
    local bShared = class.isa(oProfile, CFS.Architect.Table);
    local tRequired = bShared and {"Table"} or {"Player", "Game", "OutOfGame"};
    local tZones = {oRoot, tChildren[1], tChildren[2]};
    local tDice, tLinks, tDisplay, tCaptions = {}, {}, {}, {};
    local tSides = {D4 = 4, D6 = 6, D8 = 8, D10 = 10, D12 = 12, D16 = 16, D20 = 20, D24 = 24, D100 = 100};
    local tKinds, tIds, tCounts = {}, {}, {Zone = 0, PlayArea = 0, DicePool = 0, DMZ = 0, Deck = 0, Discard = 0, Fan = 0, Hand = 0};
    for sKind in pairs(tSides) do tCounts[sKind] = 0; end
    for nIndex, oZone in ipairs(tZones) do tIds[oZone] = nIndex; end

    -- Fixed outer diameters in millimetres. The renderer reserves four percent for clearance.
    -- The cube's circumsphere diameter is its edge times the square root of three.
    local bReading = false;
    local tDefaults = {};

    --[[!
    @fqxn CFS.Architect.Layout.defaultAccess
    @desc Captures the class defaults so untouched placements need no policy record.
    !]]
    local function defaultAccess(oZone)
        local oAccess = oZone.getAccess();
        local tPolicy = oAccess.draft();
        if (bShared) then
            tPolicy.Scope, tPolicy.Owner, tPolicy.Controller = "Game", "Game", "Game";
            for _, sKey in ipairs({"View","Peek","Draw","Place","Select"}) do
                if (tPolicy[sKey] == "Owner") then tPolicy[sKey] = "Nobody"; end
            end
            oAccess.apply(tPolicy);
        end
        tDefaults[oZone] = tPolicy;
    end
    for _, oZone in ipairs(tZones) do defaultAccess(oZone); end

    --[[!
    @fqxn CFS.Architect.Layout.container
    @desc Only plain zones accept child placements.
    !]]
    local function container(oZone)
        return tIds[oZone] and (not tKinds[oZone] or tKinds[oZone] == "Zone");
    end

    --[[!
    @fqxn CFS.Architect.Layout.dimensions
    @desc Computes the fixed logical footprint for a physical placement.
    !]]
    local function dimensions(sKind,tDeck)
        if (tMM[sKind]) then
            local n = Layout.dieSize(sKind);
            return n,n;
        end
        return Decks.size(tDeck);
    end

    --[[!
    @fqxn CFS.Architect.Layout.fit
    @desc Checks containment before changing a physical footprint. Keeps the origin unless the new size crosses a boundary.
    !]]
    local function fit(oZone,tDeck,bCheck)
        local w,h,sReason = dimensions(tKinds[oZone],tDeck);
        local p = oZone.getParentZone().getBounds();
        if (not w) then return false,oZone.getName()..". "..sReason; end
        if (oZone.isPinned()) then
            local t = oZone.getBounds();
            if (w ~= t[3] or h ~= t[4]) then return false, "Unpin "..oZone.getName().." before changing its size."; end
        end
        if (w > p[3] or h > p[4]) then
            return false,oZone.getName().." needs "..w.." x "..h.." units. Enlarge its parent zone first.";
        end
        local t = oZone.getBounds();
        local r = {math.min(t[1],p[3]-w),math.min(t[2],p[4]-h),w,h};
        if (not bCheck) then oZone.setBounds(table.unpack(r)); end
        return true,nil,r;
    end

    --[[!
    @fqxn CFS.Architect.Layout.applyBounds
    @desc Validate the entire move before committing a deck and its snapped discards.
    !]]
    local function applyBounds(tBounds,bCheck,oRemoved)
        for o in pairs(tDisplay) do
            if (o ~= oRemoved and o.isDiscard()) then
                local oDeck,_,sSide,nGap = o.getLink();
                if (oDeck and sSide ~= "None" and (tBounds[oDeck] or tBounds[o])) then
                    local d = tBounds[oDeck] or oDeck.getBounds();
                    local r = tBounds[o] or o.getBounds();
                    local x,y = d[1]+(d[3]-r[3])//2,d[2]+(d[4]-r[4])//2;
                    if (sSide == "Left") then x = d[1]-nGap-r[3];
                    elseif (sSide == "Right") then x = d[1]+d[3]+nGap;
                    elseif (sSide == "Above") then y = d[2]-nGap-r[4];
                    else y = d[2]+d[4]+nGap; end
                    local p = o.getParentZone().getBounds();
                    if (x < 0 or y < 0 or x+r[3] > p[3] or y+r[4] > p[4]) then
                        return false,o.getName().." would leave its zone. Move the deck or change the side or gap.";
                    end
                    local a = o.getBounds();
                    if (o.isPinned() and (x ~= a[1] or y ~= a[2])) then
                        return false,"Unpin "..o.getName().." before moving it.";
                    end
                    tBounds[o] = {x,y,r[3],r[4]};
                end
            end
        end
        if (not bCheck) then
            for o,r in pairs(tBounds) do o.setBounds(table.unpack(r)); end
        end
        return true;
    end

    --[[!
    @fqxn CFS.Architect.Layout.footprint
    @desc Follows the last checked deck until a recipe supplies the size. Empty cycles use the default card.
    !]]
    local function footprint(oZone,i,tDeck,oNew,oRemoved)
        local tSeen,bAffected = {},false;
        while (oZone and not tSeen[oZone]) do
            tSeen[oZone] = true;
            local nLink = tLinks[oZone];
            if (oZone == oNew or (i and nLink == i)) then
                bAffected = true;
                if (tDeck) then return tDeck,true; end
            elseif (nLink) then
                return tDecks[nLink],bAffected;
            end
            if (not oZone.isDiscard()) then break; end
            local oDeck,bMatch = oZone.getLink();
            local tOrder = bMatch and {oDeck} or oZone.sourceOrder();
            oZone = nil;
            for j = #tOrder,1,-1 do
                local o = tOrder[j];
                if (o == oRemoved) then
                    bAffected = true;
                elseif (tDisplay[o]) then
                    oZone = o;
                    break;
                end
            end
        end
        return nil,bAffected;
    end

    --[[!
    @fqxn CFS.Architect.Layout.fitRecipe
    @desc Checks a recipe or placement and its dependent discards before changing any bounds.
    !]]
    local function fitRecipe(i,tDeck,oNew,bCheck,oRemoved,bDisplay)
        if (oNew and not bDisplay and oNew.isDiscard()) then return false,"Discards start empty."; end
        if (tDeck and tDeck.kind == "Acceptance") then return false,"Acceptance rules do not supply starting cards."; end
        local tTargets = {};
        for o in pairs(tDisplay) do
            if (o ~= oRemoved and tKinds[o] ~= "PlayArea") then
                local tSize,bAffected = footprint(o,i,tDeck,oNew,oRemoved);
                if (bAffected) then
                    local ok,s,r = fit(o,tSize,true);
                    if (not ok) then return false,s; end
                    tTargets[o] = r;
                end
            end
        end
        return applyBounds(tTargets,bCheck,oRemoved);
    end

    --[[!
    @fqxn CFS.Architect.Layout.linkDiscard
    @desc Restore the previous link if a proposed change cannot fit.
    !]]
    local function linkDiscard(oZone,oDeck,bMatch,sSide,nGap)
        local oOld,bOld,sOld,nOld = oZone.getLink();
        oZone.setLink(oDeck,bMatch,sSide,nGap);
        local ok,s = fitRecipe(nil,nil,oZone,false,nil,true);
        if (not ok) then oZone.setLink(oOld,bOld,sOld,nOld); end
        return ok,s;
    end

    --[[!
    @fqxn CFS.Architect.Layout.linked
    @desc Detect links that would break if the two piles were separated.
    !]]
    local function linked(oZone)
        if (tKinds[oZone] == "Discard") then return oZone.getLink(); end
        if (tKinds[oZone] == "Deck") then
            for o in pairs(tDisplay) do
                if (o.isDiscard() and o.getLink() == oZone) then return o; end
            end
        end
        return false;
    end

    --[[!
    @fqxn CFS.Architect.Layout.setDisplay
    @desc Commits facing and ordered sources together or restores the previous selection if sizing fails.
    !]]
    local function setDisplay(oZone,bUp,tAllowed)
        local tOld,tOrder = tDisplay[oZone],oZone.sourceOrder();
        oZone.setDisplay(bUp);
        if (tAllowed) then
            for o,b in pairs(tAllowed) do oZone.setSource(o,b); end
        end
        local ok,s = fitRecipe(nil,tDecks[tLinks[oZone]],oZone,false,nil,true);
        if (not ok) then
            oZone.setDisplay(tOld.up);
            for _,o in ipairs(oZone.sourceOrder()) do oZone.setSource(o,false); end
            for _,o in ipairs(tOrder) do oZone.setSource(o,true); end
            return false,s;
        end
        tDisplay[oZone] = oZone.getDisplay();
        return true;
    end

    --[[!
    @fqxn CFS.Architect.Layout.add
    @desc Adds an object placement. A die belongs to its placement zone. The side count is saved by kind and roll results stay transient.
    !]]
    local function add(oParent, sKind)
        local nSides = tSides[sKind];
        assert((container(oParent) or (nSides and tKinds[oParent] == "DicePool")) and tCounts[sKind], "Invalid Architect object or parent.");
        local t = oParent.getBounds();
        local bPile = sKind == "Deck" or sKind == "Discard";
        local nW = math.min(t[3], sKind=="PlayArea" and 720 or bPile and 160 or 400);
        local nH = math.min(t[4], sKind=="PlayArea" and 360 or bPile and 224 or 240);
        if (not bReading and (nSides or bPile)) then
            nW,nH = dimensions(sKind);
            if (nW > t[3] or nH > t[4]) then return nil,"This placement needs "..nW.." x "..nH.." units."; end
        end
        local nOffset = 40 * (1 + #oParent.getChildZones() % 8);
        tCounts[sKind] = tCounts[sKind] + 1;
        local cZone = sKind == "PlayArea" and CFS.Architect.PlayArea or sKind == "DicePool" and CFS.Architect.DicePool or sKind == "DMZ" and CFS.Architect.DMZ or sKind == "Deck" and CFS.Architect.Deck
            or sKind == "Discard" and CFS.Architect.Discard or sKind == "Fan" and CFS.Architect.Fan
            or sKind == "Hand" and CFS.Architect.Hand or CFS.Architect.Zone;
        local bPool = tKinds[oParent] == "DicePool";
        local sName = (bPool and (oParent.getName().." ") or "")..(sKind=="Discard" and "Card Spot" or sKind=="PlayArea" and "Play Area" or sKind).." "..tCounts[sKind];
        local x,y = math.min(nOffset, t[3] - nW), math.min(nOffset, t[4] - nH);
        if (bPool and not bReading) then
            local nStep = math.max(nW,nH) + 4;
            local nColumns = math.max(1,math.floor(t[3]/nStep));
            local n = #oParent.getChildZones();
            x,y = math.min(n % nColumns * nStep,t[3]-nW),math.min(math.floor(n/nColumns)*nStep,t[4]-nH);
        end
        local oZone = cZone(sName,
            sKind == "DicePool" and "Home for dice. Select this pool to add dice." or nSides and (nSides.."-sided die.") or sKind == "Discard" and "Choose Play, Reserved or Discard in Properties." or sKind == "Deck" and "Deck placement." or sKind == "Fan" and "Card spread." or sKind == "Hand" and "Player hand." or sKind == "DMZ" and "Blocked area. No gameplay actions." or "Custom play area.",
            x, y, nW, nH);
        if (nSides) then
            local oDie = CFS.Architect.Die(nSides, oZone.getName());
            if (bPool) then oDie.setPool(oParent); end
            oZone.addMember(oDie);
            tDice[oZone] = oDie;
        end
        if (bPile or sKind=="PlayArea") then tDisplay[oZone] = oZone.getDisplay(); end
        defaultAccess(oZone);
        oParent.addChildZone(oZone);
        tZones[#tZones + 1] = oZone;
        tIds[oZone], tKinds[oZone] = #tZones, sKind;
        return oZone;
    end

    --[[!
    @fqxn CFS.Architect.Layout.move
    @desc Reparents a subtree through CoG. Preserve table position where it fits and clamp to the destination otherwise.
    !]]
    local function move(oZone, oParent, nIndex)
        assert(tIds[oZone] and tIds[oZone] > #tRequired, "Starting zones stay in place.");
        assert(container(oParent) or (tDice[oZone] and tKinds[oParent] == "DicePool"), "Drop onto a zone. Pools accept dice only.");
        assert(not oZone.isPinned(), "Unpin this object before moving it.");
        assert(oParent == oZone.getParentZone() or not linked(oZone), "Clear the discard link before changing zones.");
        local t, r = oZone.getBounds(), oParent.getBounds();
        assert(t[3] <= r[3] and t[4] <= r[4], "Resize the object to fit the destination first.");
        local o = oParent;
        while (o ~= tZones[1]) do
            assert(o ~= oZone, "A zone cannot contain itself.");
            o = o.getParentZone();
        end
        local x, y = 0, 0;
        for i, oStart in ipairs({oZone,oParent}) do
            local p = oStart;
            while (p ~= tZones[1]) do
                local a = p.getBounds();
                x, y = x+a[1]*(3-2*i), y+a[2]*(3-2*i);
                p = p.getParentZone();
            end
        end
        -- wxLuma supplies the insertion position after removing the moving node.
        local tSiblings = {};
        for _,oChild in ipairs(oParent.getChildZones()) do
            if (oChild ~= oZone) then tSiblings[#tSiblings+1] = oChild; end
        end
        nIndex = nIndex or #tSiblings+1;
        assert(math.tointeger(nIndex) and nIndex >= 1 and nIndex <= #tSiblings+1, "Invalid drop position.");
        assert(oParent ~= oRoot or nIndex >= #tRequired, "Keep the starting zones first.");
        if (oZone.getParentZone() == oParent) then oParent.removeChildZone(oZone); end
        oParent.addChildZone(oZone);
        if (tDice[oZone]) then tDice[oZone].setPool(tKinds[oParent] == "DicePool" and oParent or nil); end
        -- CoG appends children. Rotate only the trailing siblings through its public API.
        for i = nIndex,#tSiblings do
            oParent.removeChildZone(tSiblings[i]);
            oParent.addChildZone(tSiblings[i]);
        end
        oZone.setBounds(math.max(0,math.min(x,r[3]-t[3])),math.max(0,math.min(y,r[4]-t[4])),t[3],t[4]);
        -- Breadth first keeps the two required zones first and parents before children.
        tZones = {tZones[1]};
        local i = 1;
        while (i <= #tZones) do
            tIds[tZones[i]] = i;
            for _, oChild in ipairs(tZones[i].getChildZones()) do tZones[#tZones+1] = oChild; end
            i = i+1;
        end
    end

    --[[!
    @fqxn CFS.Architect.Layout.external
    @desc Resolves the current name and object index of a player hand at save time.
    !]]
    local function external(oHand)
        for _, tArea in ipairs(tAreas) do
            if (tArea.kinds[oHand] == "Hand") then
                return {Profile=tArea.profile.getName(), Object=tArea.ids[oHand]};
            end
        end
        error("Missing player hand.");
    end

    --[[!
    @fqxn CFS.Architect.Layout.resolveHand
    @desc Resolves a player hand after all profiles have been constructed.
    !]]
    local function resolveHand(sName,nIndex)
        for _, tArea in ipairs(tAreas) do
            if (tArea.profile.getName() == sName) then
                for o, sKind in pairs(tArea.kinds) do
                    if (sKind == "Hand" and tArea.ids[o] == nIndex) then return o; end
                end
            end
        end
        error("Missing discard hand in "..sName..".");
    end

    --[[!
    @fqxn CFS.Architect.Layout.encode
    @desc Records the object hierarchy in parent-first order with local references to other placements.
    !]]
    local function encode(oEvents)
        local tRows = {};
        for i, oZone in ipairs(tZones) do
            local t = oZone.getBounds();
            local tRow = {Kind = tRequired[i] or tKinds[oZone], Name = oZone.getName(),
                X = t[1], Y = t[2], Width = t[3], Height = t[4]};
            if (i > 1) then tRow.Parent = tIds[oZone.getParentZone()]; end
            local bPool = tKinds[oZone] == "DicePool";
            local oDie = bPool and oZone.getStyle() or tDice[oZone];
            if (oDie) then
                local sBody, sMarks = oDie.getColors(true);
                local tColors, tOverrides = oDie.getMarkOverrides(true), {};
                for n = 1, oDie.getSides() do
                    if (tColors[n]) then tOverrides[#tOverrides + 1] = {Number = n, Color = tColors[n]}; end
                end
                tRow.Settings = {{Material = oDie.getMaterial(true), Body = sBody, Marks = sMarks, Overrides = tOverrides}};
                if (bPool) then
                    tRow.Settings[2] = {Delay=oZone.getDelay() == -1 and "Off" or oZone.getDelay()};
                elseif (not oDie.inherits()) then
                    tRow.Settings[2] = {Inherit=0};
                end
            elseif (tDisplay[oZone]) then
                tRow.Settings = Decks.encode(oZone, tIds, tLinks, external, tDecks);
            end
            if (tKinds[oZone] == "Fan" or tKinds[oZone] == "Hand") then
                tRow.Settings = {{Spread = {oZone.getSpread()}}};
            end
            local sKind = tKinds[oZone];
            if (sKind == "Deck" or sKind == "Fan" or sKind == "Hand") then
                local nMin,nMax = oZone.getMin(),oZone.getMax();
                if (nMin ~= 0 or nMax ~= -1) then
                    -- A second record keeps the first within the reader's eight-field limit.
                    tRow.Settings[2] = {Minimum=nMin >= 0 and nMin or "Off", Maximum=nMax >= 0 and nMax or "Off"};
                end
            end
            local tAccess = oZone.getAccess().draft();
            for sKey, v in pairs(tDefaults[oZone]) do
                if ((sKey == "Rules" and #tAccess.Rules > 0) or (sKey ~= "Rules" and tAccess[sKey] ~= v)) then
                    tRow.Settings = tRow.Settings or {{}};
                    -- Keep the audience fields together within the data reader's record limit.
                    tRow.Settings[1].Access = {{Scope=tAccess.Scope, Owner=tAccess.Owner, Controller=tAccess.Controller,
                        Rules=tAccess.Rules, Audiences={{View=tAccess.View, Peek=tAccess.Peek, Draw=tAccess.Draw,
                            Place=tAccess.Place, Select=tAccess.Select}}}};
                    break;
                end
            end
            if (oZone.isPinned() or oZone.isLocked()) then
                tRow.Settings = tRow.Settings or {{}};
                if (oZone.isPinned()) then tRow.Settings[1].Pinned = 1; end
                if (oZone.isLocked()) then tRow.Settings[1].Locked = 1; end
            end
            local tHandlers = oEvents and oEvents.pack(oZone);
            if (tHandlers) then
                tRow.Settings = tRow.Settings or {{}};
                tRow.Settings[1].Handlers = tHandlers;
            end
            local tSurface = oZone.getSurface();
            local tPlay = oZone.getPresentation();
            if (tCaptions[oZone] or next(tSurface) or next(tPlay)) then
                tRow.Settings = tRow.Settings or {};
                table.insert(tRow.Settings,{Presentation=next(tPlay) and {tPlay} or nil,DisplayText=tCaptions[oZone],Surface=next(tSurface) and {tSurface} or nil});
            end
            tRows[i] = tRow;
        end
        return tRows;
    end

    if (tObjects) then
        bReading = true;
        tObjects = {table.unpack(tObjects)};
        assert(#tObjects >= #tRequired, "Missing required zones.");
        for i, tRow in ipairs(tObjects) do
            local oZone = tZones[i];
            if (i > #tRequired) then
                oZone = add(tZones[tRow.Parent], tRow.Kind);
            end
            local nX, nY, nWidth, nHeight = tRow.X, tRow.Y, tRow.Width, tRow.Height;
            assert(math.max(nX, nY, nWidth, nHeight) <= 1000000, "Architect zone bounds exceed the editor range.");
            if (i > 1) then
                local tParent = oZone.getParentZone().getBounds();
                assert(nX + nWidth <= tParent[3] and nY + nHeight <= tParent[4], "Architect child zone falls outside its parent.");
            end
            local tOptions = tRow.Settings;
            local tVisual = tOptions and tOptions[#tOptions];
            if (tVisual and (tVisual.DisplayText or tVisual.Surface or tVisual.Presentation)) then
                if (tVisual.Presentation) then oZone.setPresentation(tVisual.Presentation[1]); end
                if (tVisual.Surface) then oZone.setSurface(tVisual.Surface[1]); end
                tCaptions[oZone] = tOptions[#tOptions].DisplayText;
                -- Keep the visual record separate from limits and discard links.
                local tCopy = {};
                for k,v in pairs(tRow) do tCopy[k] = v; end
                tCopy.Settings = #tOptions > 1 and {table.unpack(tOptions,1,#tOptions-1)} or nil;
                tObjects[i],tRow = tCopy,tCopy;
            end
            oZone.setName(tRow.Name);
            if (tDice[oZone]) then tDice[oZone].setName(tRow.Name); end
            oZone.setBounds(nX, nY, nWidth, nHeight);
            if (tRow.Settings) then
                local tSettings = tRow.Settings[1];
                if (tSettings.Access) then
                    assert(tRow.Kind ~= "DMZ", "Blocked areas cannot grant access.");
                    local t = tSettings.Access[1];
                    assert(not bShared or (t.Scope == "Game" and t.Owner == "Game" and t.Controller == "Game"),
                        "Shared table objects belong to the game.");
                    local a = t.Audiences[1];
                    oZone.getAccess().apply({Scope=t.Scope, Owner=t.Owner, Controller=t.Controller, Rules=t.Rules,
                        View=a.View, Peek=a.Peek, Draw=a.Draw, Place=a.Place, Select=a.Select});
                end
                local tLimits = tRow.Settings[2];
                if (tLimits and (tRow.Kind == "Deck" or tRow.Kind == "Hand" or tRow.Kind == "Fan")) then
                    oZone.setThresholds(tLimits.Minimum == "Off" and -1 or tLimits.Minimum,
                        tLimits.Maximum == "Off" and -1 or tLimits.Maximum);
                end
                if (tSettings.Spread) then oZone.setSpread(tSettings.Spread[1]); end
                oZone.setPinned(tRow.Settings[1].Pinned == 1);
                oZone.setLocked(tRow.Settings[1].Locked == 1);
            end
            local bPool = tRow.Kind == "DicePool";
            local oDie = bPool and oZone.getStyle() or tDice[oZone];
            if (oDie) then
                local tOptions = tRow.Settings[2];
                if (bPool) then
                    oZone.setDelay(tOptions.Delay == "Off" and -1 or tOptions.Delay);
                elseif (tOptions) then
                    oDie.setInherit(tOptions.Inherit ~= 0);
                end
                local tDie = tRow.Settings[1];
                oDie.setMaterial(tDie.Material);
                oDie.setColors(tDie.Body, tDie.Marks);
                for _, tMark in ipairs(tDie.Overrides) do oDie.setMarkColor(tMark.Number, tMark.Color); end
            end
        end
        bReading = false;
    end

    --[[!
    @fqxn CFS.Architect.Layout.resolveSources
    @desc Binds local sources and profile hand references after object creation, then releases the saved records.
    !]]
    local function resolveSources(oEvents)
        if (not tObjects) then return; end
        local tSources = {};
        for _, oZone in ipairs(tZones) do
            tSources[oZone] = tDisplay[oZone] or tKinds[oZone] == "Fan" or tKinds[oZone] == "Hand";
        end
        for i, oZone in ipairs(tZones) do
            local tSettings = tObjects[i].Settings;
            if (oEvents and tSettings and tSettings[1].Handlers) then
                oEvents.restore(oZone, tSettings[1].Handlers);
            end
            if (tDisplay[oZone]) then
                Decks.decode(oZone, tObjects[i].Settings, tDecks, tZones, tLinks, tSources, resolveHand);
                tDisplay[oZone] = tSources[oZone];
            end
        end
        tObjects = nil;
    end

    --[[!
    @fqxn CFS.Architect.Layout.sources
    @desc Lists local sources followed by player hands qualified by profile.
    !]]
    local function sources(oTarget)
        local t = {};
        for _, o in ipairs(tZones) do
            if (o ~= oTarget and (tDisplay[o] or tKinds[o] == "Fan" or tKinds[o] == "Hand")) then t[#t+1] = o; end
        end
        local tLabels, tHands = {}, {};
        for _, tArea in ipairs(tAreas) do
            if (tArea.profile ~= oProfile) then
                for o, sKind in pairs(tArea.kinds) do
                    if (sKind == "Hand") then
                        tLabels[o] = tArea.profile.getName().." / "..o.getName();
                        tHands[#tHands+1] = o;
                    end
                end
            end
        end
        --[[!
        @fqxn CFS.Architect.Layout.handBefore
        @desc Groups hands alphabetically by player profile and hand name.
        !]]
        local function handBefore(a,b)
            return tLabels[a]:lower() < tLabels[b]:lower();
        end
        table.sort(tHands,handBefore);
        for _, o in ipairs(tHands) do t[#t+1] = o; end
        return t,tLabels;
    end

    --[[!
    @fqxn CFS.Architect.Layout.destinations
    @desc Reverse the Accept From checklists. Card filters and player permissions still apply.
    !]]
    local function destinations(oSource)
        local tNames = {};
        for i = 0,#tAreas do
            local a = tAreas[i];
            if (a.profile == oProfile or tKinds[oSource] == "Hand") then
                for o,v in pairs(a.display) do
                    if (o ~= oSource and (not next(v.sources) or v.sources[oSource])) then
                        local s = a.profile.getName().." / "..o.getName().." (#"..a.ids[o]..")";
                        tNames[#tNames+1] = s..(not next(v.sources) and " (any source)" or "");
                    end
                end
            end
        end
        table.sort(tNames);
        return tNames;
    end

    --[[!
    @fqxn CFS.Architect.Layout.canDelete
    @desc Protects permanent zones and nonempty containers. Reports restrictions that deletion would clear.
    !]]
    local function canDelete(oZone)
        if (not tKinds[oZone]) then return false, "Starting zones are required."; end
        if (#oZone.getChildZones() > 0 or oZone.getMemberCount() > (tDice[oZone] and 1 or 0)) then
            return false, "Move or remove the contents of this zone first.";
        end
        if (tKinds[oZone] == "Deck" and linked(oZone)) then return false,"Clear the discard link before deleting this deck."; end
        if (tKinds[oZone] == "Hand") then
            for _, tArea in pairs(tAreas) do
                if (tArea.profile ~= oProfile) then
                    for oTarget,tView in pairs(tArea.display) do
                        if (tView.sources[oZone]) then
                            return false,"Uncheck this hand in "..tArea.profile.getName().." / "..oTarget.getName().." first.";
                        end
                    end
                end
            end
        end
        if (tDisplay[oZone]) then
            local ok,s = fitRecipe(nil,nil,nil,true,oZone);
            if (not ok) then return false,s; end
        end
        local tAffected = {};
        for oTarget, tView in pairs(tDisplay) do
            if (tView.sources[oZone] and next(tView.sources) == oZone and not next(tView.sources, oZone)) then
                tAffected[#tAffected + 1] = oTarget.getName();
            end
        end
        return true, #tAffected > 0 and "\n\nThis removes the last allowed source. These placements will accept cards from any source: "..table.concat(tAffected, ", ") or "";
    end

    --[[!
    @fqxn CFS.Architect.Layout.remove
    @desc Detaches a leaf, clears incoming links and keeps all remaining indices valid.
    !]]
    local function remove(oZone)
        assert(canDelete(oZone));
        if (tDisplay[oZone]) then fitRecipe(nil,nil,nil,false,oZone); end
        local oParent = oZone.getParentZone();
        local nIndex = tIds[oZone];
        if (tDice[oZone]) then tDice[oZone].setPool(nil); oZone.removeMember(tDice[oZone]); end
        oParent.removeChildZone(oZone);
        for oTarget, tView in pairs(tDisplay) do
            if (tView.sources[oZone]) then
                oTarget.setSource(oZone, false);
                tDisplay[oTarget] = oTarget.getDisplay();
            end
        end
        tDefaults[oZone] = nil;
        table.remove(tZones, nIndex);
        for i = nIndex, #tZones do tIds[tZones[i]] = i; end
        tCaptions[oZone] = nil;
        tIds[oZone], tKinds[oZone], tDice[oZone], tDisplay[oZone], tLinks[oZone] = nil, nil, nil, nil, nil;
        return oParent;
    end

    --[[!
    @fqxn CFS.Architect.Layout.normalize
    @desc Fits saved physical objects only after capturing the unchanged layout for dirty tracking.
    !]]
    local function normalize(tWarnings)
        local tBounds = {};
        for _, o in ipairs(tZones) do
            if (tDice[o] or tDisplay[o] and tKinds[o] ~= "PlayArea") then
                local tRecipe = tDisplay[o] and footprint(o) or nil;
                local bOK, sReason, r = fit(o, tRecipe,true);
                if (bOK) then tBounds[o] = r;
                else tWarnings[#tWarnings + 1] = oProfile.getName().." / "..sReason; end
            end
        end
        local ok,s = applyBounds(tBounds);
        if (not ok) then tWarnings[#tWarnings+1] = oProfile.getName().." / "..s; end
    end

    return {profile = oProfile, shared = bShared, root = oRoot, captions = tCaptions, fit = fit, setDisplay = setDisplay, checkRecipe = fitRecipe, normalize = normalize,
        applyBounds = applyBounds, linkDiscard = linkDiscard,
        ids = tIds, areas = tAreas, resolveSources = resolveSources,
        dice = tDice, decks = tDecks, links = tLinks, display = tDisplay, sources = sources, destinations = destinations, move = move,
        add = add, container = container, kinds = tKinds, grid = tGrid, encode = encode, canDelete = canDelete, remove = remove};
end

--[[!
@fqxn CFS.Architect.Layout.previewSeat
@desc Instantiates a seat from the current objects so throws never change the edited profile or another seat.
!]]
function Layout.previewSeat(tLayout)
    local oArea = tLayout.shared and CFS.Architect.Table() or CFS.Architect.Profile(tLayout.profile.getName());
    local tCopy = create(oArea, tLayout.encode(), tLayout.decks, tLayout.grid, tLayout.areas);
    tCopy.resolveSources();
    return tCopy;
end

--[[!
@fqxn CFS.Architect.Layout.open
@desc Opens one game's profile collection. The current layout and unsaved edits stay in memory until Save Layout.
!]]
function Layout.open(pArchitect)
    local tData, fSave = Storage.open(pArchitect);
    local tPhases, oEvents, tRound, tTurns = {};
    local tClock = tData.Clock and tData.Clock[1];
    local oClock = CFS.Architect.Clock(tClock and tClock.Settings);

    --[[!
    @fqxn CFS.Architect.Layout.phaseName
    @desc Adds a recurring phase or renames an existing phase while keeping labels unique.
    !]]
    local function phaseName(sName, nIndex)
        sName = sName:match("^%s*(.-)%s*$");
        for i, oPhase in ipairs(tPhases) do
            assert(i == nIndex or oPhase.getName():lower() ~= sName:lower(), "Choose a unique phase name.");
        end
        if (nIndex) then
            tPhases[nIndex].setName(sName);
        else
            tPhases[#tPhases + 1] = CFS.Architect.Phase(sName, #tPhases == 0, "");
        end
    end

    --[[!
    @fqxn CFS.Architect.Layout.removePhase
    @desc Preserves the initial Setup phase.
    !]]
    local function removePhase(nIndex)
        assert(tPhases[nIndex] and not tPhases[nIndex].isSetup(), "Setup is required.");
        tTurns.checkPhase(tPhases[nIndex]);
        oEvents.removePhase(tPhases[nIndex]);
        table.remove(tPhases, nIndex);
    end

    assert(tData.Phases and #tData.Phases > 0, "Architect.lua requires a Phases list starting with Setup.");
    for i, tPhase in ipairs(tData.Phases) do
        phaseName(tPhase.Name);
        tPhases[i].setNotes(tPhase.Notes);
    end
    local tLayouts, tDecks, tWarnings = {}, {}, {};
    tTurns = require("Architect.Turns").create(tLayouts,tPhases);
    local tSettings = assert(tData.Table and tData.Grid and tData.Grid[1],
        "Missing Grid or Table. Reset Architect from the Game menu to start over.");
    assert(tSettings.Spacing >= 1 and tSettings.Spacing <= 1000000, "Invalid grid spacing.");
    assert(tSettings.ZoomRate >= 1 and tSettings.ZoomRate <= 100, "Invalid zoom rate.");
    local tRules = {saved=tSettings.Rules};
    local tGrid = {visible = tSettings.Visible == 1, snap = tSettings.Snap == 1,
        spacing = tSettings.Spacing, zoomRate = tSettings.ZoomRate};
    for i, tDraft in ipairs(tData.Decks) do
        for _, tRule in ipairs(tDraft.rules) do
            assert(type(tRule.id) == "string" and type(tRule.label) == "string" and
                type(tRule.column) == "string" and type(tRule.value) == "string", "Invalid recipe fields.");
        end
        tDecks[i] = tDraft.kind == "Acceptance" and CFS.Architect.AcceptanceRecipe(tDraft) or CFS.Architect.DeckRecipe(tDraft);
    end
    local sOriginal;

    --[[!
    @fqxn CFS.Architect.Layout.limits
    @desc Derives the game's inclusive player range from all profiles. Optional roles still require at least one player in total.
    !]]
    local function limits()
        local nRequired, nAvailable = 0, 0;
        for _, tLayout in ipairs(tLayouts) do
            local nLow, nHigh = tLayout.profile.limits();
            nRequired  = nRequired + nLow;
            nAvailable = nAvailable + nHigh;
        end
        return math.max(1, nRequired), math.min(99, nAvailable);
    end

    --[[!
    @fqxn CFS.Architect.Layout.external
    @desc Resolves the current name and object index of a player hand at save time.
    !]]
    local function external(oHand)
        for _, tArea in ipairs(tAreas) do
            if (tArea.kinds[oHand] == "Hand") then
                return {Profile=tArea.profile.getName(), Object=tArea.ids[oHand]};
            end
        end
        error("Missing player hand.");
    end

    --[[!
    @fqxn CFS.Architect.Layout.resolveHand
    @desc Resolves a player hand after all profiles have been constructed.
    !]]
    local function resolveHand(sName,nIndex)
        for _, tArea in ipairs(tAreas) do
            if (tArea.profile.getName() == sName) then
                for o, sKind in pairs(tArea.kinds) do
                    if (sKind == "Hand" and tArea.ids[o] == nIndex) then return o; end
                end
            end
        end
        error("Missing discard hand in "..sName..".");
    end

    --[[!
    @fqxn CFS.Architect.Layout.encodeGame
    @desc Stores shared settings once and keeps each profile's object list independent.
    !]]
    local function encodeGame()
        local tRecipes, tProfiles, tSchedule = {}, {}, {};
        for i, oPhase in ipairs(tPhases) do
            tSchedule[i] = {Name = oPhase.getName(), Timing = oPhase.isSetup() and "BeforeFirstTurn" or "EachTurn",
                Notes = oPhase.getNotes(), Handlers = oEvents.pack(oPhase)};
        end
        for i, oRecipe in ipairs(tDecks) do tRecipes[i] = oRecipe.draft(); end
        for i, tLayout in ipairs(tLayouts) do
            local nLow, nHigh = tLayout.profile.limits();
            local nTurn;
            if (tLayout.turn) then
                for j,v in ipairs(tTurns.list) do if (v == tLayout.turn) then nTurn = j; break; end end
                assert(nTurn,"Unknown turn for "..tLayout.profile.getName()..".");
            end
            tProfiles[i] = {Name = tLayout.profile.getName(), Minimum = nLow, Maximum = nHigh, Turn = nTurn, Objects = tLayout.encode(oEvents)};
        end
        local tClockRows = oClock.encode(oEvents.pack(oClock));
        local tSavedClock = (tData.Clock or #tClockRows > 0) and tClockRows or nil;
        -- Keep the root within the data reader's eight-field limit.
        local tOrder = oEvents.encode(tLayouts, tPhases);
        local tRoundRows = tRound.encode();
        if (tOrder and tSavedClock) then
            tOrder[1].Round, tRoundRows = tRoundRows, nil;
        end
        return Storage.encode({Version = 1, Clock = tSavedClock, Round = tRoundRows, Events = tOrder, Table = tLayouts[0].encode(oEvents), Decks = tRecipes, Profiles = tProfiles,
            Grid = {{Visible = tGrid.visible and 1 or 0, Snap = tGrid.snap and 1 or 0,
                Spacing = tGrid.spacing, ZoomRate = tGrid.zoomRate, Rules = tRules.saved, Turns = tTurns.encode(oEvents)}}, Phases = tSchedule});
    end

    --[[!
    @fqxn CFS.Architect.Layout.changed
    @desc Detects changes across profiles, including inactive ones.
    !]]
    local function changed()
        return encodeGame() ~= sOriginal;
    end

    --[[!
    @fqxn CFS.Architect.Layout.save
    @desc Checks for concurrent edits before committing the entire game in one settings write.
    !]]
    local function save()
        if (not changed()) then return; end
        assert(limits() <= 99, "Profile minimums require more than 99 players.");
        local sData = encodeGame();
        fSave(sData);
        sOriginal = sData;
    end

    --[[!
    @fqxn CFS.Architect.Layout.fitAll
    @desc Checks every linked placement before changing any profile.
    !]]
    local function fitAll(nIndex, oRecipe, oNew)
        for _, tLayout in pairs(tLayouts) do
            local bOK, sReason = tLayout.checkRecipe(nIndex, oRecipe, oNew, true);
            if (not bOK) then return false, tLayout.profile.getName().." / "..sReason; end
        end
        for _, tLayout in pairs(tLayouts) do tLayout.checkRecipe(nIndex, oRecipe, oNew); end
        return true;
    end

    --[[!
    @fqxn CFS.Architect.Layout.profileNames
    @desc Returns the current profile labels in selector order.
    !]]
    local function profileNames()
        local tNames = {};
        for i, tLayout in ipairs(tLayouts) do tNames[i] = tLayout.profile.getName(); end
        return tNames;
    end

    --[[!
    @fqxn CFS.Architect.Layout.selectProfile
    @desc Returns the shared area at zero or a player template at its one-based index.
    !]]
    local function selectProfile(nIndex)
        return assert(tLayouts[nIndex], "Unknown player profile.");
    end

    --[[!
    @fqxn CFS.Architect.Layout.checkName
    @desc Prevents duplicate names while allowing case changes on the current profile.
    !]]
    local function checkName(sName, nExcept)
        sName = sName:match("^%s*(.-)%s*$");
        assert(sName:lower() ~= "shared table", "Shared Table is reserved for the game area.");
        for i, sOther in ipairs(profileNames()) do
            assert(i == nExcept or sName:lower() ~= sOther:lower(), "Choose a unique player profile name.");
        end
        return sName;
    end

    --[[!
    @fqxn CFS.Architect.Layout.profileReferences
    @desc Validates every profile audience. A rename updates matching grants, while removal rejects outstanding references.
    !]]
    local function profileReferences(sOld, sNew)
        local tKnown = {};
        for _, sName in ipairs(profileNames()) do tKnown[sName] = true; end
        for _, tArea in pairs(tLayouts) do
            local tZones = {tArea.root};
            for oZone in pairs(tArea.kinds) do tZones[#tZones+1] = oZone; end
            for _, oChild in ipairs(tArea.root.getChildZones()) do
                if (not tArea.kinds[oChild]) then tZones[#tZones+1] = oChild; end
            end
            for _, oZone in ipairs(tZones) do
                local oAccess = oZone.getAccess();
                local tPolicy, bChanged = oAccess.draft(), false;
                for _, sKey in ipairs({"View","Peek","Draw","Place","Select"}) do
                    if (type(tPolicy[sKey]) == "table") then
                        for _, tEntry in ipairs(tPolicy[sKey]) do
                            local sReference = tEntry.Profile;
                            if (sReference == sOld) then
                                assert(sNew, "Remove "..sOld.." from "..tArea.profile.getName().." / "..oZone.getName().." ("..sKey..") first.");
                                tEntry.Profile, bChanged = sNew, true;
                            else
                                assert(tKnown[sReference], "Unknown player profile in "..oZone.getName()..".");
                            end
                        end
                    end
                end
                if (bChanged) then oAccess.apply(tPolicy); end
            end
        end
    end

    --[[!
    @fqxn CFS.Architect.Layout.renameProfile
    @desc Renames a template without replacing its contents.
    !]]
    local function renameProfile(nIndex, sName)
        assert(nIndex > 0, "Select a player profile.");
        local oProfile = selectProfile(nIndex).profile;
        local sOld = oProfile.getName();
        oProfile.setName(checkName(sName, nIndex));
        profileReferences(sOld, oProfile.getName());
        for _, tSlot in ipairs(tRound.slots) do
            if (tSlot.Profile == sOld) then tSlot.Profile = oProfile.getName(); end
        end
    end

    --[[!
    @fqxn CFS.Architect.Layout.removeProfile
    @desc Removes a profile together with its placements while retaining at least one profile.
    !]]
    local function removeProfile(nIndex)
        assert(nIndex > 0 and #tLayouts > 1 and tLayouts[nIndex], "Keep at least one player profile.");
        local tRemoved = tLayouts[nIndex];
        for _, tSlot in ipairs(tRound.slots) do
            assert(tSlot.Profile ~= tRemoved.profile.getName(), "Remove this profile from Rounds before deleting it.");
        end
        for _, tArea in pairs(tLayouts) do
            if (tArea ~= tRemoved) then
                for oDeck,tView in pairs(tArea.display) do
                    for oSource in pairs(tView.sources) do
                        assert(not tRemoved.kinds[oSource], "Remove the hand reference in "..tArea.profile.getName().." / "..oDeck.getName().." first.");
                    end
                end
            end
        end
        profileReferences(tRemoved.profile.getName());
        table.remove(tLayouts, nIndex);
    end

    --[[!
    @fqxn CFS.Architect.Layout.setAcceptanceRecipe
    @desc Replaces a shared incoming filter across the table and every player profile.
    !]]
    local function stackReferences(old,new)
        local function change(t)
            local changed=false;
            for _,key in ipairs({"Incoming","TargetFilter"}) do
                if (t and t[key]==old) then
                    assert(new,"Remove this filter from stacking settings first.");
                    t[key],changed=new,true;
                end
            end
            return changed;
        end
        for _,area in pairs(tLayouts) do
            for o,kind in pairs(area.kinds) do
                if (kind=="PlayArea") then
                    local t=o.getPresentation();
                    if (change(t)) then o.setPresentation(t); end
                end
            end
        end
        for _,item in ipairs(tRules.saved and tRules.saved[1].Details or {}) do change(item.Style[1]); end
    end

    local function setAcceptanceRecipe(nIndex,oRecipe)
        local oOld = tDecks[nIndex];
        assert(class.isa(oRecipe,CFS.Architect.AcceptanceRecipe) and (not oOld or oOld.kind == "Acceptance"), "Invalid acceptance recipe.");
        if (oOld) then
            if (oOld.name~=oRecipe.name) then stackReferences(oOld.name,oRecipe.name); end
            for _, tArea in pairs(tLayouts) do
                for o in pairs(tArea.display) do
                    if (o.getAcceptance() == oOld) then o.setAcceptance(oRecipe); end
                end
            end
        end
        tDecks[nIndex] = oRecipe;
    end

    --[[!
    @fqxn CFS.Architect.Layout.removeRecipe
    @desc Checks every profile before removing an unused recipe and adjusting later references.
    !]]
    local function removeRecipe(nIndex)
        assert(tDecks[nIndex], "Select a recipe.");
        for _, tLayout in pairs(tLayouts) do
            for o in pairs(tLayout.display) do
                assert(o.getAcceptance() ~= tDecks[nIndex], "Unassign this filter from "..tLayout.profile.getName().." / "..o.getName().." first.");
            end
            for _, nLink in pairs(tLayout.links) do
                assert(nLink ~= nIndex, "Unassign this recipe in "..tLayout.profile.getName().." first.");
            end
        end
        if (tDecks[nIndex].kind=="Acceptance") then stackReferences(tDecks[nIndex].name,nil); end
        table.remove(tDecks, nIndex);
        for _, tLayout in pairs(tLayouts) do
            for oZone, nLink in pairs(tLayout.links) do
                if (nLink > nIndex) then tLayout.links[oZone] = nLink - 1; end
            end
        end
    end

    --[[!
    @fqxn CFS.Architect.Layout.appendProfile
    @desc Constructs one named template and binds it to the shared game operations.
    !]]
    local function appendProfile(sName, tObjects, bShared, tSource)
        if (tSource) then
            assert(not tSource.shared, "Shared Table cannot be duplicated.");
            local nRequired = tSource.profile.limits();
            for _,a in ipairs(tLayouts) do nRequired = nRequired + a.profile.limits(); end
            assert(nRequired <= 99, "Copying this profile would require more than 99 players.");
            tObjects = tSource.encode(oEvents);
        end
        local oProfile = bShared and CFS.Architect.Table() or CFS.Architect.Profile(checkName(sName));
        local tLayout = create(oProfile, tObjects, tDecks, tGrid, tLayouts);
        tLayout.phases, tLayout.phaseName, tLayout.removePhase = tPhases, phaseName, removePhase;
        tLayout.turns = tTurns;
        if (tSource) then
            tLayout.profile.limits(tSource.profile.limits());
            tLayout.turn = tSource.turn;
            tLayout.resolveSources(oEvents);
            -- Grants to the profile itself follow the new copy. Other profile references stay shared.
            for o in pairs(tLayout.ids) do
                local a = o.getAccess();
                local t = a.draft();
                local bChanged = false;
                for _,sKey in ipairs({"View","Peek","Draw","Place","Select"}) do
                    if (type(t[sKey]) == "table") then
                        for _,v in ipairs(t[sKey]) do
                            if (v.Profile == tSource.profile.getName()) then
                                v.Profile = oProfile.getName();
                                bChanged = true;
                            end
                        end
                    end
                end
                if (bChanged) then a.apply(t); end
            end
        end
        tLayout.events = oEvents;
        tLayout.clock = oClock;
        tLayout.rules = tRules;
        tLayout.round = tRound;
        tLayout.setAcceptanceRecipe = setAcceptanceRecipe;
        tLayout.removeProfile, tLayout.removeRecipe = removeProfile, removeRecipe;
        tLayout.changed, tLayout.save, tLayout.fitRecipe = changed, save, fitAll;
        tLayout.limits, tLayout.warnings = limits, tWarnings;
        tLayout.profileNames, tLayout.selectProfile = profileNames, selectProfile;
        tLayout.addProfile, tLayout.renameProfile = appendProfile, renameProfile;
        tLayouts[bShared and 0 or #tLayouts + 1] = tLayout;
        return #tLayouts;
    end

    appendProfile(nil, tData.Table, true);
    for _, tProfile in ipairs(tData.Profiles) do
        local nIndex = appendProfile(tProfile.Name, (assert(tProfile.Objects, "Missing player objects.")));
        tLayouts[nIndex].profile.limits(tProfile.Minimum, tProfile.Maximum);
    end
    assert(#tLayouts > 0 and limits() <= 99, "Invalid player profile limits.");
    tRound = require("Architect.Round").create(tData.Round or (tData.Events and tData.Events[1].Round), profileNames());
    oEvents = CFS.Architect.Events(tLayouts, tPhases, tData.Events);
    tTurns.restore(tSettings.Turns,tData.Profiles,oEvents);
    if (tClock and tClock.Handlers) then oEvents.restore(oClock, tClock.Handlers); end
    for i, tPhase in ipairs(tData.Phases) do
        if (tPhase.Handlers) then oEvents.restore(tPhases[i], tPhase.Handlers); end
    end
    for _, tLayout in pairs(tLayouts) do
        tLayout.events = oEvents;
        tLayout.round = tRound;
        tLayout.resolveSources(oEvents);
    end
    profileReferences();
    sOriginal = encodeGame();
    assert(sOriginal == Storage.encode(tData), "Invalid or incomplete Architect settings.");
    for _, tLayout in pairs(tLayouts) do tLayout.normalize(tWarnings); end
    return tLayouts[1];
end

return Layout;
