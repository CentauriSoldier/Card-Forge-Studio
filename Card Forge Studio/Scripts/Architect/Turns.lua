--[[!
@fqxn CFS.Architect.Turns
@desc Ordered references to reusable phases. Profiles share turn definitions by identity.
!]]
local Turns = {};

--[[!
@fqxn CFS.Architect.Turns.create
@desc Bind the phase library and profile assignments to one game's turn list.
!]]
function Turns.create(tAreas,tPhases)
    local t = {list={}};

    --[[!
    @fqxn CFS.Architect.Turns.define
    @desc Create, rename or duplicate a sequence without copying its phase definitions.
    !]]
    function t.define(sName,tRename,tCopy)
        sName = sName:match("^%s*(.-)%s*$");
        assert(sName ~= "" and #sName <= 128 and sName:lower() ~= "all phases", "Choose a turn name of 1 to 128 bytes. All phases is reserved.");
        for _,v in ipairs(t.list) do
            assert(v == tRename or v.name:lower() ~= sName:lower(), "Choose a unique turn name.");
        end
        if (tRename) then tRename.name = sName; return tRename; end
        local v = {name=sName, phases={}};
        if (tCopy) then
            for i,o in ipairs(tCopy.phases) do v.phases[i] = o; end
        end
        t.list[#t.list+1] = v;
        return v;
    end

    function t.remove(i)
        local v = assert(t.list[i], "Select a turn.");
        for _,a in ipairs(tAreas) do
            assert(a.turn ~= v, "Choose another turn for "..a.profile.getName().." first.");
        end
        table.remove(t.list,i);
    end

    function t.checkPhase(oPhase)
        for _,v in ipairs(t.list) do
            for _,o in ipairs(v.phases) do
                assert(o ~= oPhase, "Remove this phase from "..v.name.." first.");
            end
        end
    end

    --[[!
    @fqxn CFS.Architect.Turns.sequence
    @desc Resolve the profile's sequence. Unassigned profiles use library order after Setup.
    !]]
    function t.sequence(a)
        local tOrder = {};
        for _,o in ipairs(a.turn and a.turn.phases or tPhases) do
            if (not o.isSetup()) then tOrder[#tOrder+1] = o; end
        end
        return tOrder;
    end

    function t.encode(oEvents)
        if (#t.list == 0) then return nil; end
        local tRows = {};
        for i,v in ipairs(t.list) do
            local r = {Name=v.name, Phases={}};
            for j,o in ipairs(v.phases) do
                assert(not o.isSetup(),"Setup runs only once.");
                r.Phases[j] = {ID=oEvents.phaseID(o)};
            end
            tRows[i] = r;
        end
        return tRows;
    end

    function t.restore(tRows,tProfiles,oEvents)
        local tByID = {};
        for _,o in ipairs(tPhases) do
            if (not o.isSetup()) then tByID[oEvents.phaseID(o)] = o; end
        end
        for _,r in ipairs(tRows or {}) do
            local v = t.define(r.Name);
            for j,p in ipairs(r.Phases) do
                v.phases[j] = assert(tByID[p.ID], "Missing recurring phase in "..v.name..".");
            end
        end
        for i,p in ipairs(tProfiles) do
            if (p.Turn) then tAreas[i].turn = assert(t.list[p.Turn], "Missing turn for "..p.Name.."."); end
        end
    end
    return t;
end

return Turns;
