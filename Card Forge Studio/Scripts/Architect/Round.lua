--[[!
@fqxn CFS.Architect.Round
@desc One shared round schedule. Each resolved entry identifies a seat, independent of the viewing player.
!]]
local Round = {};

--[[!
@fqxn CFS.Architect.Round.create
@desc Load optional saved rows. An empty list follows table seating automatically.
@param table tSaved Optional layout records.
@param table tNames Names of player profiles in seat order.
@ret table tRound Editable schedule with encoding and turn resolution.
!]]
function Round.create(tSaved, tNames)
    local tData = tSaved and tSaved[1] or {Direction="Clockwise", Slots={}};
    assert(tData.Direction == "Clockwise" or tData.Direction == "Counterclockwise", "Unknown round direction.");
    local tRound = {direction=tData.Direction, slots=tData.Slots};
    local tKnown = {};
    for _, sName in ipairs(tNames) do tKnown[sName] = true; end
    for _, tSlot in ipairs(tRound.slots) do
        assert(tKnown[tSlot.Profile], "Unknown round profile: "..tostring(tSlot.Profile));
        local nFixed = tSlot.Fixed;
        assert((tSlot.Variable == "Count" and nFixed == nil) or
            (not tSlot.Variable and math.tointeger(nFixed) and nFixed >= 1 and nFixed <= 99), "Invalid round count.");
    end

    --[[!
    @fqxn CFS.Architect.Round.encode
    @desc Omit the default automatic schedule so earlier layouts remain unchanged.
    @ret table|nil tRecords Round settings for layout storage.
    !]]
    function tRound.encode()
        if (#tRound.slots == 0 and tRound.direction == "Clockwise") then return nil; end
        return {{Direction=tRound.direction, Slots=tRound.slots}};
    end

    --[[!
    @fqxn CFS.Architect.Round.resolve
    @desc Snapshot one round, starting with seat one. Each profile continues where its previous slot stopped.
        Ignore unoccupied profiles. Fixed counts wrap if a profile takes more turns than it has seats.
    @param table tSeats Participating seats in clockwise order, each with a profile.
    @ret table tTurns Seat indices in turn order. The last turn completes the round.
    !]]
    function tRound.resolve(tSeats)
        local tTurns, tByName, tNext = {}, {}, {};
        for i = 1, #tSeats do
            local nSeat = (tRound.direction == "Clockwise" or i == 1) and i or #tSeats-i+2;
            if (#tRound.slots == 0) then
                tTurns[i] = nSeat;
            else
                local sName = tSeats[nSeat].profile.getName();
                local tGroup = tByName[sName] or {};
                tGroup[#tGroup+1] = nSeat;
                tByName[sName] = tGroup;
            end
        end
        for _, tSlot in ipairs(tRound.slots) do
            local sName = tSlot.Profile;
            local tGroup = tByName[sName];
            if (tGroup) then
                local nCount = tSlot.Fixed;
                if (tSlot.Variable == "Count") then
                    local nPrevious = CFE.Profile.Count;
                    CFE.Profile.Count = #tGroup;
                    nCount = CFE.Profile.Count;
                    CFE.Profile.Count = nPrevious;
                end
                local nIndex = tNext[sName] or 1;
                for i = 1, nCount do
                    tTurns[#tTurns+1] = tGroup[nIndex];
                    nIndex = nIndex % #tGroup+1;
                end
                tNext[sName] = nIndex;
            end
        end
        return tTurns;
    end
    return tRound;
end

return Round;
