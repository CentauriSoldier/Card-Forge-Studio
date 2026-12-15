-- Local authority for the reduced Run Bun deal. Effects and scoring stay manual.
return function(Cards)
    local oGame = CardForgeEngine.Game();
    local oStack = oGame.createStack("actions");
    local oField = CardForgeEngine.Playfield();
    local tZones, tDefinitions = {}, {};
    local nRevision, sPhase, sActor = 0, "Table", "Dog";
    local sOwner, nTarget;
    local tUsed = {};
    local Table = {};
    local tSeats = {Dog = "Havoc", ["Bun A"] = "Survival", ["Bun B"] = "Survival"};

    for _, tNames in ipairs({
        {"Dog", "Dog hand", "Havoc deck", "Havoc discard"},
        {"Day and interval", "Center", "Survival deck", "Survival discard"},
        {"Brace A", "Choice A", "Bun A hand"},
        {"Brace B", "Choice B", "Bun B hand"},
    }) do
        local oRow = CardForgeEngine.Row();
        oField.addRow(oRow);
        for _, sName in ipairs(tNames) do
            local tOptions = {Name = sName};
            local fZone = CardForgeEngine.Zone;
            if (sName:match(" hand$")) then
                fZone, tOptions.Capacity = CardForgeEngine.Hand, 5;
            elseif (sName:match(" deck$")) then
                fZone = CardForgeEngine.Deck;
            elseif (sName:match(" discard$")) then
                fZone = CardForgeEngine.Discard;
            elseif (sName ~= "Center") then
                tOptions.Capacity = sName == "Dog" and 1 or 2;
            end
            local oZone = fZone(nil, tOptions);
            tZones[sName] = oZone;
            oGame.addZone(oZone);
            oRow.addZone(oZone);
        end
    end
    for _, tGroup in ipairs(Cards.Opening) do
        local sName = tGroup[1];
        for nIndex = 2, #tGroup do
            local nOrder = sName:match(" deck$") and #tGroup + 2 - nIndex or nIndex;
            local tCard = assert(Cards.ByKey[tGroup[nOrder]]);
            local oCard = CardForgeEngine.Card(nil, tCard.Name, tCard.Type);
            tDefinitions[oCard.getInstanceID()] = tCard;
            oGame.addCard(oCard, tZones[sName].getID());
        end
    end

    function Table.check()
        local tSeen, nCount = {}, 0;
        for _, oRow in oField.eachRow() do
            for _, oZone in oRow.eachZone() do
                for nIndex, oCard in oZone.eachCard() do
                    local sID = oCard.getInstanceID();
                    local tLocation = oGame.getCardLocation(sID);
                    assert(tDefinitions[sID] and not tSeen[sID]);
                    assert(tLocation.ZoneID == oZone.getID() and tLocation.Index == nIndex);
                    tSeen[sID], nCount = true, nCount + 1;
                end
            end
        end
        assert(nCount == 38);
        return nCount;
    end

    function Table.view(sSeat)
        assert(tSeats[sSeat]);
        local tView = {Revision = nRevision, Phase = sPhase, Actor = sActor, Seat = sSeat,
            Owner = sOwner, Target = nTarget, Deck = tSeats[sSeat], Zones = {}};
        for sName, oZone in pairs(tZones) do
            local tList = {};
            tView.Zones[sName] = tList;
            local bBrace = sName:match("^Brace");
            local bHidden = bBrace or sName:match(" deck$") or
                (sName:match(" hand$") and sName ~= sSeat.." hand");
            for nIndex, oCard in oZone.eachCard() do
                local sID = oCard.getInstanceID();
                local tCard = tDefinitions[sID];
                local tItem = {Image = tCard.Back};
                if (not bHidden) then
                    tItem.ID, tItem.Name, tItem.Type, tItem.Image = sID, tCard.Name, tCard.Type, tCard.Front;
                elseif (bBrace and sSeat == "Bun "..sName:sub(-1)) then
                    tItem.Inspect = tCard.Front;
                end
                tList[nIndex] = tItem;
            end
        end
        return tView;
    end

    function Table.request(sSeat, nObserved, sAction, sID, sBrace, nPosition)
        if (nObserved ~= nRevision) then return false, "Table changed. Select again."; end
        local sDeck = tSeats[sSeat];
        if (not sDeck) then return false, "Unknown seat."; end
        local bManual = sPhase == "Table";
        if (not bManual and sActor ~= sSeat) then return false, "Waiting for "..sActor; end
        local oHand = tZones[sSeat.." hand"];
        local oSource, oDestination, sType;
        local sNext, sNextActor = sPhase, sActor;
        local sOther = sOwner == "Bun A" and "Bun B" or "Bun A";
        if (sAction == "Draw" and bManual) then
            oSource, oDestination = tZones[sDeck.." deck"], oHand;
            if (#oHand >= oHand.getCapacity()) then return false, "Hand full. Play or discard first."; end
            if (#oSource == 0) then return false, "Deck empty."; end
            sID = oSource.getCard("Top").getInstanceID();
        elseif (sAction == "Pass" and not bManual) then
            sID = nil;
        elseif (sAction == "Play" or (sAction == "Discard" and bManual)) then
            if (not tDefinitions[sID]) then return false, "Select a card first."; end
            local tCard = tDefinitions[sID];
            sType = tCard.Type;
            oSource = oHand;
            if (bManual and sType == "Choice" and sSeat ~= "Dog" and sAction == "Play") then
                oSource = tZones["Choice "..sSeat:sub(-1)];
            elseif (bManual and sAction == "Discard" and tCard.Set == sDeck and tZones.Center.indexOf(sID)) then
                oSource = tZones.Center;
            end
            if (not oSource.indexOf(sID)) then return false, "Select a card in your own hand."; end
            oDestination = sAction == "Play" and tZones.Center or tZones[sDeck.." discard"];
            if (bManual and sType == "Chase" and sAction == "Play") then
                if ((sBrace ~= "Brace A" and sBrace ~= "Brace B") or (nPosition ~= 1 and nPosition ~= 2)) then
                    return false, "Click a face-down Bun to target it.";
                end
                sNext, sNextActor = "Startle", "Dog";
            end
        else
            return false, "Finish the current response first.";
        end
        if (not bManual) then
            if (sType and sType ~= sPhase and not (sPhase == "Other" and
                (sType == "Nice" or sType == "Nasty") and not tUsed[sType])) then
                return false, "That card cannot respond here.";
            end
            if (sPhase == "Startle" and sType) then
                sNext, sNextActor = "Panic", sOwner;
            elseif (sPhase == "Panic" or sPhase == "Startle") then
                sNext, sNextActor = "Other", sOther;
            elseif (sPhase == "Other") then
                if (not sType or tUsed.Nice or tUsed.Nasty) then sNext, sNextActor = "Prep", sOwner; end
            else
                sNext, sNextActor = "Table", "Dog";
            end
        end
        local tChecks = {};
        if (sID) then
            tChecks[1] = {CardID = sID, Check = function()
                return nObserved == nRevision and oSource.indexOf(sID) ~= nil;
            end};
        end
        oStack.push(CardForgeEngine.Operation(sAction, function()
            if (sID) then oGame.moveCard(sID, oDestination.getID()); end
            if (sNext == "Startle") then
                sOwner, nTarget, tUsed = "Bun "..sBrace:sub(-1), nPosition, {};
            elseif (sPhase == "Other" and sType) then
                tUsed[sType] = true;
            elseif (sNext == "Table") then
                sOwner, nTarget = nil, nil;
            end
            sPhase, sActor, nRevision = sNext, sNextActor, nRevision + 1;
        end, tChecks));
        local tResult = oGame.resolveNext("actions");
        if (tResult.Status ~= "Resolved") then return false, tResult.Reason; end
        Table.check();
        return true;
    end
    Table.check();
    return Table;
end;
