-- Original Forge image-path normalization, independent of the old window backend.
return function(sRelative)
    assert(rawtype(sRelative) == "string", "Image path must be a string.");
    local sPath = sRelative:gsub("\\", "/");
    assert(not sPath:match("^/") and not sPath:find(":", 1, true), "Image path must be relative to the game.");
    local tParts = {};
    for sPart in sPath:gmatch("[^/]+") do
        if (sPart == "..") then
            assert(#tParts > 0, "Image path leaves the game folder.");
            tParts[#tParts] = nil;
        elseif (sPart ~= ".") then
            tParts[#tParts + 1] = sPart;
        end
    end
    return table.concat(tParts, "/");
end;
