--[[!
@fqxn CFS.Modules.PrintOverlays
@desc Loads print-preview profiles. Immediate folders are categories; Lua files are overlays.
!]]
local PrintOverlays = {};
local _pProfiles    = assert(debug.getinfo(1, "S").source:match("^@(.+[/\\])")).."PrintOverlays";
local _tArguments   = {M = 2, L = 2, C = 6, Z = 0, R = 5, E = 4};

local function positive(nValue)
    return type(nValue) == "number" and nValue > 0 and nValue < math.huge;
end

--[[!
@fqxn CFS.Modules.PrintOverlays.Functions.validate
@desc Validates image dimensions and closed, finite pixel-coordinate outlines.
@param table tProfile Profile returned by a Lua file.
!]]
function PrintOverlays.validate(tProfile)
    assert(type(tProfile) == "table", "Profile must return a table.");
    assert(type(tProfile.Name) == "string" and tProfile.Name:match("%S"), "Profile requires a display name.");
    assert(positive(tProfile.DPI), "Profile requires positive DPI.");
    assert(type(tProfile.Image) == "table" and positive(tProfile.Image.Width) and positive(tProfile.Image.Height), "Profile requires positive image dimensions.");
    assert(tProfile.Image.Width % 1 == 0 and tProfile.Image.Height % 1 == 0, "Image dimensions must be whole pixels.");
    for _, sOutline in ipairs({"Trim", "Safe"}) do
        local tOutline = tProfile[sOutline];
        assert(type(tOutline) == "table" and #tOutline > 0, sOutline.." outline is missing.");
        local bOpen = false;
        for _, tCommand in ipairs(tOutline) do
            assert(type(tCommand) == "table" and _tArguments[tCommand[1]], "Unknown outline command.");
            local sCommand = tCommand[1];
            assert(#tCommand == _tArguments[sCommand] + 1, "Incorrect outline argument count.");
            for nIndex = 2, #tCommand do
                local nValue = tCommand[nIndex];
                assert(type(nValue) == "number" and nValue == nValue and math.abs(nValue) < math.huge, "Outline coordinates must be finite.");
            end
            if (sCommand == "M") then
                assert(not bOpen, "Close each outline before starting another."); bOpen = true;
            elseif (sCommand == "Z") then
                assert(bOpen, "Close requires an open outline."); bOpen = false;
            elseif (sCommand == "R" or sCommand == "E") then
                assert(not bOpen and positive(tCommand[4]) and positive(tCommand[5]), "Invalid rectangle or ellipse.");
                if (sCommand == "R") then assert(tCommand[6] >= 0 and tCommand[6] <= math.min(tCommand[4], tCommand[5]) / 2, "Invalid corner radius."); end
            else
                assert(bOpen, "Line or curve requires a starting point.");
            end
        end
        assert(not bOpen, "Outline must be closed.");
    end
    return tProfile;
end

--[[!
@fqxn CFS.Modules.PrintOverlays.Functions.load
@desc Reads category folders and profile files once. Invalid profiles are returned as errors, never substituted.
@param string|nil pRoot Optional profile root for isolated tests.
@ret table tCategories Sorted categories containing sorted Profiles.
@ret table tErrors File-specific load errors.
!]]
function PrintOverlays.load(pRoot)
    pRoot = pRoot or _pProfiles;
    local tCategories, tErrors = {}, {};
    local tFolders, sError = io.listdirs(pRoot, false);
    if (not tFolders) then return tCategories, {sError or "Cannot read print overlay categories."}; end
    for _, pFolder in ipairs(tFolders) do
        local sCategory = pFolder:gsub("\\", "/"):match("([^/]+)/*$");
        local tCategory = {Name = sCategory, Profiles = {}};
        local tFiles, sReason = io.listfiles(pFolder, false);
        if (not tFiles) then tErrors[#tErrors + 1] = sReason; end
        for _, pFile in ipairs(tFiles or {}) do
            local sFile = pFile:gsub("\\", "/"):match("([^/]+)$");
            if (sFile:lower():match("%.lua$")) then
                local bOK, tProfile = pcall(function()
                    local fProfile = assert(loadfile(pFile, "t", {}));
                    return PrintOverlays.validate(fProfile());
                end);
                if (bOK) then
                    tProfile.ID = sCategory.."/"..sFile;
                    tProfile.File = sFile;
                    tCategory.Profiles[#tCategory.Profiles + 1] = tProfile;
                else
                    tErrors[#tErrors + 1] = pFile..": "..tostring(tProfile);
                end
            end
        end
        table.sort(tCategory.Profiles, function(tLeft, tRight)
            if (tLeft.Name == tRight.Name) then return tLeft.File < tRight.File; end
            return tLeft.Name < tRight.Name;
        end);
        tCategories[#tCategories + 1] = tCategory;
    end
    table.sort(tCategories, function(tLeft, tRight) return tLeft.Name < tRight.Name; end);
    return tCategories, tErrors;
end

--[[!
@fqxn CFS.Modules.PrintOverlays.Functions.matches
@desc Requires the native upload size; preview scaling never changes format compatibility.
!]]
function PrintOverlays.matches(tProfile, nWidth, nHeight)
    return tProfile ~= nil and tProfile.Image.Width == nWidth and tProfile.Image.Height == nHeight;
end

--[[!
@fqxn CFS.Modules.PrintOverlays.Functions.measure
@desc Return horizontal and vertical extents in upload pixels. Measure cubic curves at their extrema, since their control points can lie outside the cut.
@param table tProfile Validated print profile.
@return table tAxes Upload, cut, safe and edge spans on each axis.
!]]
function PrintOverlays.measure(tProfile)
    local function bounds(tCommands, nAxis)
        local nLow, nHigh, nLast = math.huge, -math.huge, 0;
        local function include(nValue)
            nLow, nHigh = math.min(nLow, nValue), math.max(nHigh, nValue);
        end
        for _, tCommand in ipairs(tCommands) do
            local sOp, nValue = tCommand[1], tCommand[nAxis + 1];
            if (sOp == "R" or sOp == "E") then
                include(nValue);
                include(nValue + tCommand[nAxis + 3]);
            elseif (sOp == "C") then
                local nNext, nEnd = tCommand[nAxis + 3], tCommand[nAxis + 5];
                local nA = nEnd - 3 * nNext + 3 * nValue - nLast;
                local nB = 2 * (nLast - 2 * nValue + nNext);
                local nC = nValue - nLast;
                local function extremum(nT)
                    if (nT > 0 and nT < 1) then
                        local nU = 1 - nT;
                        include(nU^3 * nLast + 3 * nU^2 * nT * nValue + 3 * nU * nT^2 * nNext + nT^3 * nEnd);
                    end
                end
                local nDelta = nB * nB - 4 * nA * nC;
                if (math.abs(nA) < 1e-12) then
                    if (nB ~= 0) then extremum(-nC / nB); end
                elseif (nDelta >= 0) then
                    extremum((-nB + math.sqrt(nDelta)) / (2 * nA));
                    extremum((-nB - math.sqrt(nDelta)) / (2 * nA));
                end
                nLast = nEnd;
                include(nEnd);
            elseif (sOp ~= "Z") then
                nLast = nValue;
                include(nLast);
            end
        end
        return nLow, nHigh;
    end
    local tAxes = {};
    for nAxis, nSize in ipairs({tProfile.Image.Width, tProfile.Image.Height}) do
        local nCut, nCutEnd = bounds(tProfile.Trim, nAxis);
        local nSafe, nSafeEnd = bounds(tProfile.Safe, nAxis);
        tAxes[nAxis] = {{0, nSize}, {nCut, nCutEnd}, {nSafe, nSafeEnd},
            {0, nCut}, {nCutEnd, nSize}, {nCut, nSafe}, {nSafeEnd, nCutEnd}};
    end
    return tAxes;
end

return PrintOverlays;
