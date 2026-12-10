-- Completion names are generated on demand for editors, never while drawing.
-- The existing UserEnv owns name discovery; Rust owns the editor controls.
local Completions = {};
local nRevision = 0;
local nBuiltRevision = -1;
local tItems = {};

function Completions.Path(sPrefix, sKey)
    if (sKey:find("[%c]")) then return nil; end
    local bIdentifier = sKey:match("^[%a_][%w_]*$") and not (" and break do else elseif end false for function goto if in local nil not or repeat return then true until while "):find(" "..sKey.." ", 1, true);
    if (sPrefix == "") then return bIdentifier and sKey or nil; end
    return bIdentifier and (sPrefix.."."..sKey) or (sPrefix.."["..string.format("%q", sKey).."]");
end

function Completions.MarkDirty()
    nRevision = nRevision + 1;
end

function Completions.Read()
    if (nBuiltRevision ~= nRevision) then
        tItems = UserEnv.GetCompletionEntries();
        table.sort(tItems, function(a, b) return a.name < b.name; end);
        nBuiltRevision = nRevision;
    end
    return tItems;
end

return Completions;
