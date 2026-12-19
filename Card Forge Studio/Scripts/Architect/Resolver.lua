--[[!
@fqxn CFS.Architect.Resolver
@desc Check resolver settings and preview pending work without executing game scripts.
!]]
local Resolver = {};

--[[!
@fqxn CFS.Architect.Resolver.check
@desc Validate the permanent root, independent resolvers and nested parent relationships.
@param table tRows Resolver definitions.
@ret table tByName Definitions by name.
!]]
function Resolver.check(tRows)
    local tByName = {};
    assert(tRows[1] and tRows[1].Name == "Primary" and tRows[1].Parent == "", "Keep Primary independent.");
    for _, tRow in ipairs(tRows) do
        local sName = tRow.Name;
        assert(sName:match("^[%a_][%w_]*$") and sName ~= "Immediate" and sName ~= "Inherit" and not tByName[sName],
            "Invalid or duplicate resolver name: "..sName);
        tByName[sName] = tRow;
    end
    for _, tRow in ipairs(tRows) do
        local tSeen, sName = {}, tRow.Name;
        while (sName ~= "") do
            assert(not tSeen[sName], "Circular resolver nesting at "..sName);
            tSeen[sName] = true;
            sName = assert(tByName[sName], "Unknown parent resolver: "..sName).Parent;
        end
    end
    return tByName;
end

--[[!
@fqxn CFS.Architect.Resolver.preview
@desc Preview one incident. Each active child occupies one position in its parent.
    Independent roots are shown separately. No runtime choices or conditions are evaluated.
@param table tRows Resolver definitions.
@param table tItems Pending actions in submission order.
@param number nLimit Total actions permitted across branches.
@ret table tLines Ordered diagnostic lines.
!]]
function Resolver.preview(tRows, tItems, nLimit)
    local tByName = Resolver.check(tRows);
    local tPending, tLines = {}, {};
    local function log(sLine) tLines[#tLines+1] = sLine; end
    for i, tItem in ipairs(tItems) do
        if (i > nLimit) then
            log("Chain stopped at limit "..nLimit..". Next item: "..tItem.Label);
            break;
        end
        if (tItem.Resolver == "Immediate") then
            log("Immediate  /  "..tItem.Label);
        else
            local sName, tEntry = tItem.Resolver, tItem;
            while (sName ~= "") do
                local tRow = assert(tByName[sName], "Unknown resolver: "..sName);
                local bNew = not tPending[sName];
                local tList = tPending[sName] or {};
                tPending[sName] = tList;
                tList[#tList+1] = tEntry;
                if (not bNew) then break; end
                tEntry, sName = {Child=sName}, tRow.Parent;
            end
        end
    end
    local function show(tRow, sPad)
        local tList = tPending[tRow.Name];
        local bStack = tRow.Mode == "Stack";
        local sWhen = tRow.Resolve == "Default" and (bStack and "After passes" or "Automatic") or tRow.Resolve;
        log(sPad..tRow.Name.."  /  "..tRow.Mode.."  /  "..sWhen);
        for i = 1, #tList do
            local tItem = tList[bStack and #tList-i+1 or i];
            if (tItem.Child) then show(tByName[tItem.Child], sPad.."    ");
            else log(sPad.."    "..i..". "..tItem.Label); end
        end
    end
    for _, tRow in ipairs(tRows) do
        if (tRow.Parent == "" and tPending[tRow.Name]) then show(tRow, ""); end
    end
    return tLines;
end

return Resolver;
