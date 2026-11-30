--[[!
@fqxn CFS.Manual.Containers
@desc Parses nested manual containers without interpreting fenced or indented code. Dimensions are CSS pixels or parent-relative percentages.
!]]
local Containers = {};

function Containers.attributes(sText, tParent)
    local tAttributes = {};
    local sRemaining = sText;
    while (sRemaining:match("%S")) do
        local sKey, sValue, nNext = sRemaining:match('^%s+([a-z]+)="([^"]*)"()');
        assert(sKey and ({width = true, height = true, x = true, y = true, align = true})[sKey], "Invalid Container attribute. Use width, height, x, y, or align.");
        assert(not tAttributes[sKey], "Duplicate Container attribute: "..sKey);
        if (sKey == "align") then assert(sValue == "left" or sValue == "center" or sValue == "right", "Container alignment must be left, center, or right.");
        else
            local sNumber, sUnit = sValue:match("^(%d+%.?%d*)(%%?)$");
            local nValue = tonumber(sNumber);
            assert(nValue and nValue < math.huge and (sKey == "x" or sKey == "y" or nValue > 0), "Invalid Container dimension: "..sKey);
            sValue = tostring(nValue)..sUnit;
        end
        tAttributes[sKey] = sValue;
        sRemaining = sRemaining:sub(nNext);
    end
    if (tAttributes.x or tAttributes.y) then
        assert(tParent and tParent.width and tParent.height, "Positioned containers require a parent with explicit width and height.");
    end
    if (tAttributes.height and tAttributes.height:sub(-1) == "%") then assert(tParent and tParent.height, "Percentage height requires a parent with explicit height."); end
    return tAttributes;
end

function Containers.parse(sSource)
    local tRoot = {children = {}};
    local tStack = {tRoot};
    local sFence;
    local function append(sLine)
        local tChildren = tStack[#tStack].children;
        if (type(tChildren[#tChildren]) ~= "string") then tChildren[#tChildren + 1] = ""; end
        tChildren[#tChildren] = tChildren[#tChildren]..sLine.."\n";
    end
    for sLine in (sSource:gsub("\r\n", "\n"):gsub("\r", "\n").."\n"):gmatch("([^\n]*)\n") do
        local sRun = sLine:match("^ ? ? ?(```+)") or sLine:match("^ ? ? ?(~~~+)");
        if (sFence) then
            append(sLine);
            if (sRun and sRun:sub(1, 1) == sFence:sub(1, 1) and #sRun >= #sFence and sLine:match("^%s*[`~]+%s*$")) then sFence = nil; end
        elseif (sRun) then sFence = sRun; append(sLine);
        else
            local sAttributes = sLine:match("^ ? ? ?<Container(.-)>%s*$");
            if (sAttributes) then
                assert(#tStack < 33, "Containers exceed the nesting limit of 32.");
                local tNode = {attributes = Containers.attributes(sAttributes, tStack[#tStack].attributes), children = {}};
                local tChildren = tStack[#tStack].children;
                tChildren[#tChildren + 1] = tNode;
                tStack[#tStack + 1] = tNode;
            elseif (sLine:match("^ ? ? ?</Container>%s*$")) then
                assert(#tStack > 1, "Container end has no start.");
                tStack[#tStack] = nil;
            else append(sLine); end
        end
    end
    assert(#tStack == 1, "Container is missing </Container>.");
    return tRoot;
end

function Containers.open(tAttributes)
    local tCSS = {"position:relative", "display:flow-root", "box-sizing:border-box"};
    local tData = {};
    for _, sKey in ipairs({"width", "height", "x", "y", "align"}) do
        local sValue = tAttributes[sKey];
        if (sValue) then
            tData[#tData + 1] = ' data-container-'..sKey..'="'..sValue..'"';
            if (sKey ~= "align") then tCSS[#tCSS + 1] = ({x = "left", y = "top"})[sKey] or sKey; tCSS[#tCSS] = tCSS[#tCSS]..":"..sValue..(sValue:sub(-1) == "%" and "" or "px"); end
        end
    end
    if (tAttributes.x or tAttributes.y) then tCSS[#tCSS + 1] = "position:absolute"; tCSS[#tCSS + 1] = "left:"..(tAttributes.x and tAttributes.x..(tAttributes.x:sub(-1) == "%" and "" or "px") or "0"); tCSS[#tCSS + 1] = "top:"..(tAttributes.y and tAttributes.y..(tAttributes.y:sub(-1) == "%" and "" or "px") or "0"); end
    if (not tAttributes.width) then tCSS[#tCSS + 1] = "width:100%"; end
    if (tAttributes.align == "center") then tCSS[#tCSS + 1] = "margin-left:auto;margin-right:auto";
    elseif (tAttributes.align == "right") then tCSS[#tCSS + 1] = "margin-left:auto;margin-right:0"; end
    return '<div class="manual-container"'..table.concat(tData)..' style="'..table.concat(tCSS, ";")..'">';
end

return Containers;
