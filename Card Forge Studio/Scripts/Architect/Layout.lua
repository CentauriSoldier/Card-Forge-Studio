--[[!
@fqxn CFS.Architect.Layout
@desc Creates the three initial zones and stores their rectangles together in the selected game's Info.ini. No game data is written until save.
!]]
local Layout = {};
local Decks = require("Architect.Decks");
local INI = require("Plugins.INI");
require("CoG.load")();

--[[!
@fqxn CFS.Architect.Layout.open
@desc Opens the specified game settings path and returns a new layout with independent CoG instances.
!]]
function Layout.open(pInfo)
    local tZones = {
        CFS.Architect.Zone("Table Zone", "The entire tabletop.", 0, 0, 1600, 1000),
        CFS.Architect.Zone("Game Zone", "Objects in play.", 0, 0, 1500, 1000),
        CFS.Architect.Zone("Out of Game Zone", "Objects removed from play.", 1500, 0, 100, 1000),
    };
    tZones[1].addChildZone(tZones[2]);
    tZones[1].addChildZone(tZones[3]);
    local tGrid = {visible = true, snap = false, spacing = 40, zoomRate = 25};
    local tDice, tDecks, tLinks, tDisplay = {}, {}, {}, {};
    local tSides = {D4 = 4, D6 = 6, D8 = 8, D10 = 10, D12 = 12, D16 = 16, D20 = 20, D24 = 24, D100 = 100};
    local tKinds, tIds, tCounts = {}, {}, {Zone = 0, Deck = 0};
    for sKind in pairs(tSides) do tCounts[sKind] = 0; end
    for nIndex, oZone in ipairs(tZones) do tIds[oZone] = nIndex; end

    -- Fixed outer diameters in millimetres. The renderer reserves four percent for clearance.
    -- The cube's circumsphere diameter is its edge times the square root of three.
    local tMM = {D4=26,D6=16*math.sqrt(3),D8=25,D10=23,D12=24,D16=25,D20=26,D24=28,D100=45};
    local bReading = false;

    --[[!
    @fqxn CFS.Architect.Layout.dimensions
    @desc Computes the fixed logical footprint for a physical placement.
    !]]
    local function dimensions(sKind,tDeck)
        if (tMM[sKind]) then
            local n = math.floor(tMM[sKind]*64/(25.4*0.96)+0.5);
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
        if (w > p[3] or h > p[4]) then
            return false,oZone.getName().." needs "..w.." x "..h.." units. Enlarge its parent zone first.";
        end
        if (not bCheck) then
            local t = oZone.getBounds();
            oZone.setBounds(math.min(t[1],p[3]-w),math.min(t[2],p[4]-h),w,h);
        end
        return true;
    end

    --[[!
    @fqxn CFS.Architect.Layout.fitRecipe
    @desc Checks all linked placements before committing a shared format change.
    !]]
    local function fitRecipe(i,tDeck,oNew)
        local tTargets = {};
        for _, o in ipairs(tZones) do
            if (o == oNew or (i and tLinks[o] == i)) then
                local ok,s = fit(o,tDeck,true);
                if (not ok) then return false,s; end
                tTargets[#tTargets+1] = o;
            end
        end
        for _, o in ipairs(tTargets) do fit(o,tDeck); end
        return true;
    end

    --[[!
    @fqxn CFS.Architect.Layout.add
    @desc Adds an object placement. A die belongs to its placement zone. The side count is saved by kind and roll results stay transient.
    !]]
    local function add(oParent, sKind)
        local nSides = tSides[sKind];
        assert(tIds[oParent] and not tDice[oParent] and tKinds[oParent] ~= "Deck" and tCounts[sKind], "Invalid Architect object or parent.");
        local t = oParent.getBounds();
        local nW = math.min(t[3], sKind == "Deck" and 160 or 400);
        local nH = math.min(t[4], sKind == "Deck" and 224 or 240);
        if (not bReading and (nSides or sKind == "Deck")) then
            nW,nH = dimensions(sKind);
            if (nW > t[3] or nH > t[4]) then return nil,"This placement needs "..nW.." x "..nH.." units."; end
        end
        local nOffset = 40 * (1 + #oParent.getChildZones() % 8);
        tCounts[sKind] = tCounts[sKind] + 1;
        local oZone = CFS.Architect.Zone(sKind.." "..tCounts[sKind],
            nSides and (nSides.."-sided die.") or sKind == "Deck" and "Deck placement." or "Custom play area.",
            math.min(nOffset, t[3] - nW), math.min(nOffset, t[4] - nH), nW, nH);
        if (nSides) then
            local oDie = CFS.Architect.Die(nSides, oZone.getName());
            oZone.addMember(oDie);
            tDice[oZone] = oDie;
        end
        if (sKind == "Deck") then tDisplay[oZone] = {discard=false, up=false, sources={}}; end
        oParent.addChildZone(oZone);
        tZones[#tZones + 1] = oZone;
        tIds[oZone], tKinds[oZone] = #tZones, sKind;
        return oZone;
    end

    --[[!
    @fqxn CFS.Architect.Layout.move
    @desc Reparents a subtree through CoG. Preserve table position where it fits and clamp to the destination otherwise.
    !]]
    local function move(oZone, oParent)
        assert(tIds[oZone] and tIds[oZone] > 3, "The three starting zones stay in place.");
        assert(tIds[oParent] and not tDice[oParent] and tKinds[oParent] ~= "Deck", "Drop onto a zone.");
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
        if (oZone.getParentZone() == oParent) then oParent.removeChildZone(oZone); end
        oParent.addChildZone(oZone);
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
    @fqxn CFS.Architect.Layout.encode
    @desc Keeps the original three rows and appends typed objects with parent indices and optional grid settings.
    !]]
    local function encode()
        local tRows, tNames, tSerial = {}, {"Table Zone","Game Zone","Out of Game Zone"}, {};
        for nIndex, oZone in ipairs(tZones) do
            local sPrefix = "";
            if (nIndex > 3) then
                local sKind = tKinds[oZone];
                tSerial[sKind] = (tSerial[sKind] or 0)+1;
                tNames[nIndex] = sKind.." "..tSerial[sKind];
                sPrefix = tKinds[oZone]..","..tIds[oZone.getParentZone()]..",";
            end
            if (tDice[oZone]) then
                local sMaterial = tDice[oZone].getMaterial();
                if (sMaterial ~= "Plain") then sPrefix = sPrefix.."@"..sMaterial..","; end
                local tMarks = tDice[oZone].getMarkOverrides();
                for i = 1, tDice[oZone].getSides() do
                    if (tMarks[i]) then sPrefix = sPrefix.."!"..i..":"..tMarks[i]:sub(2)..","; end
                end
                local sBody, sMark = tDice[oZone].getColors();
                if (sBody ~= "#198DA1" or sMark ~= "#FFF1C9") then
                    sPrefix = sPrefix..sBody:sub(2)..","..sMark:sub(2)..",";
                end
            end
            tRows[nIndex] = sPrefix..table.concat(oZone.getBounds(), ",");
        end
        if (not tGrid.visible or tGrid.snap or tGrid.spacing ~= 40) then
            tRows[#tRows + 1] = table.concat({"Grid", tGrid.visible and 1 or 0, tGrid.snap and 1 or 0, tGrid.spacing}, ",");
        end
        if (tGrid.zoomRate ~= 25) then tRows[#tRows + 1] = "Zoom,"..tGrid.zoomRate; end
        return table.concat(tRows, "|")..Decks.encode(tDecks,tZones,tNames,tLinks,tDisplay);
    end

    local sSaved = INI.GetValue(pInfo, "Architect", "ZoneBounds");
    if (sSaved ~= "") then
        bReading = true;
        local nCount = 0;
        local sBase, sBuild = sSaved:match("^(.-)|Build,(.+)$");
        sBase = sBase or sSaved;
        local sLayout, sRate = sBase:match("^(.-)|Zoom,(%d+)$");
        if (sRate) then
            tGrid.zoomRate = tonumber(sRate);
            assert(tGrid.zoomRate >= 1 and tGrid.zoomRate <= 100, "Invalid zoom rate.");
        end
        sLayout = sLayout or sBase;
        local sRows, sVisible, sSnap, sSpacing = sLayout:match("^(.-)|Grid,([01]),([01]),(%d+)$");
        if (sRows) then
            tGrid.visible, tGrid.snap, tGrid.spacing = sVisible == "1", sSnap == "1", tonumber(sSpacing);
            assert(tGrid.spacing >= 1 and tGrid.spacing <= 1000000, "Invalid grid spacing.");
        end
        for sRow in (sRows or sLayout):gmatch("[^|]+") do
            nCount = nCount + 1;
            if (nCount > 3) then
                local sKind, sParent, sBounds = sRow:match("^(%w+),(%d+),(.+)$");
                assert(sKind and tZones[tonumber(sParent)], "Invalid Architect parent.");
                local oZone = add(tZones[tonumber(sParent)], sKind);
                if (tDice[oZone]) then
                    local sMaterial, sRest = sBounds:match("^@([%a ]+),(.+)$");
                    if (sMaterial) then
                        tDice[oZone].setMaterial(sMaterial);
                        sBounds = sRest;
                    end
                    while (sBounds:sub(1,1) == "!") do
                        local sValue, sColor, sTail = sBounds:match("^!(%d+):(%x%x%x%x%x%x),(.+)$");
                        assert(sTail, "Invalid die number color.");
                        tDice[oZone].setMarkColor(tonumber(sValue), "#"..sColor);
                        sBounds = sTail;
                    end
                    local sBody, sMark, sRect = sBounds:match("^(%x%x%x%x%x%x),(%x%x%x%x%x%x),(%d+,%d+,%d+,%d+)$");
                    if (sRect) then
                        tDice[oZone].setColors("#"..sBody, "#"..sMark);
                        sBounds = sRect;
                    end
                end
                sRow = sBounds;
            end
            local sX, sY, sWidth, sHeight = sRow:match("^(-?%d+),(-?%d+),(%d+),(%d+)$");
            assert(sX and tZones[nCount], "Invalid Architect zone bounds.");
            local nX, nY, nWidth, nHeight = tonumber(sX), tonumber(sY), tonumber(sWidth), tonumber(sHeight);
            local tRoot = (nCount == 1 and tZones[1] or tZones[nCount].getParentZone()).getBounds();
            assert(nX >= 0 and nY >= 0 and math.max(nX, nY, nWidth, nHeight) <= 1000000,
                "Architect zone bounds exceed the editor range.");
            assert(nCount == 1 or (nX + nWidth <= tRoot[3] and nY + nHeight <= tRoot[4]),
                "Architect child zone falls outside its parent.");
            tZones[nCount].setBounds(nX, nY, nWidth, nHeight);
        end
        if (sBuild) then Decks.decode(sBuild,tDecks,tZones,tKinds,tLinks,tDisplay); end
        assert(nCount == #tZones and encode() == sSaved, "Incomplete Architect zone bounds.");
    end
    bReading = false;
    --[[!
    @fqxn CFS.Architect.Layout.sources
    @desc Returns other deck placements in layout order, including unassigned decks.
    !]]
    local function sources(oTarget)
        local t = {};
        for _, o in ipairs(tZones) do
            if (o ~= oTarget and tDisplay[o]) then t[#t+1] = o; end
        end
        return t;
    end

    local sOriginal = encode();
    local tWarnings = {};
    for _, o in ipairs(tZones) do
        if (tDice[o] or tDisplay[o]) then
            local ok,s = fit(o,tDecks[tLinks[o]]);
            if (not ok) then tWarnings[#tWarnings+1] = s; end
        end
    end

    --[[!
    @fqxn CFS.Architect.Layout.changed
    @desc Reports whether the working rectangles differ from the saved layout.
    !]]
    local function changed()
        return encode() ~= sOriginal;
    end

    --[[!
    @fqxn CFS.Architect.Layout.save
    @desc Commits the edited rectangles together. Refuses to replace a layout changed elsewhere.
    !]]
    local function save()
        if (not changed()) then return; end
        assert(INI.GetValue(pInfo, "Architect", "ZoneBounds") == sSaved, "The layout changed on disk. Reopen Architect before saving.");
        local sData = encode();
        INI.SetValue(pInfo, "Architect", "ZoneBounds", sData);
        sSaved, sOriginal = sData, sData;
    end

    return {root = tZones[1], fit = fit, fitRecipe = fitRecipe, warnings = tWarnings, dice = tDice, decks = tDecks, links = tLinks, display = tDisplay, sources = sources, move = move, add = add, kinds = tKinds, grid = tGrid, changed = changed, save = save};
end

return Layout;
