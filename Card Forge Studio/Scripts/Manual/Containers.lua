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
        assert(sKey and ({width = true, height = true, x = true, y = true, align = true, contentalign = true, background = true, style = true, glossary = true, padding = true, shape = true, radius = true})[sKey], "Invalid Container attribute. Use width, height, x, y, align, contentalign, background, style, glossary, padding, shape, or radius.");
        assert(not tAttributes[sKey], "Duplicate Container attribute: "..sKey);
        if (sKey == "background") then
            assert(sValue:match("^#%x+$") and (#sValue == 7 or #sValue == 9), "Container backgrounds require #RRGGBB or #RRGGBBAA.");
            sValue = sValue:lower();
        elseif (sKey == "style" or sKey == "glossary") then
            assert(sValue:match("^[A-Za-z_][A-Za-z0-9_-]*$"), "Container style must be a named text style.");
        elseif (sKey == "shape") then
            assert(sValue == "rectangle" or sValue == "rounded" or sValue == "circle", "Container shape must be rectangle, rounded, or circle.");
        elseif (sKey == "padding" or sKey == "radius") then
            local nValue = tonumber(sValue);
            assert(sValue:match("^%d+%.?%d*$") and nValue and nValue < math.huge, "Container padding and radius must be nonnegative pixels.");
            sValue = tostring(nValue);
        elseif (sKey == "align" or sKey == "contentalign") then assert(sValue == "left" or sValue == "center" or sValue == "right", "Container alignment must be left, center, or right.");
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
    assert(not tAttributes.radius or tAttributes.shape == "rounded", 'Use radius with shape="rounded".');
    if (tAttributes.shape == "circle") then
        assert(tonumber(tAttributes.width) and tonumber(tAttributes.height) and tonumber(tAttributes.width) == tonumber(tAttributes.height), "Circle containers require equal width and height in pixels.");
    end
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
    local tCSS = {"position:relative", "display:flow-root", "box-sizing:border-box", "overflow:hidden"};
    local tData = {};
    if (tAttributes.contentalign) then tData[#tData + 1] = ' data-content-align="'..tAttributes.contentalign..'"'; end
    for _, sKey in ipairs({"width", "height", "x", "y", "align"}) do
        local sValue = tAttributes[sKey];
        if (sValue) then
            tData[#tData + 1] = ' data-container-'..sKey..'="'..sValue..'"';
            if (sKey ~= "align") then tCSS[#tCSS + 1] = ({x = "left", y = "top"})[sKey] or sKey; tCSS[#tCSS] = tCSS[#tCSS]..":"..sValue..(sValue:sub(-1) == "%" and "" or "px"); end
        end
    end
    if (tAttributes.x or tAttributes.y) then tCSS[#tCSS + 1] = "position:absolute"; tCSS[#tCSS + 1] = "left:"..(tAttributes.x and tAttributes.x..(tAttributes.x:sub(-1) == "%" and "" or "px") or "0"); tCSS[#tCSS + 1] = "top:"..(tAttributes.y and tAttributes.y..(tAttributes.y:sub(-1) == "%" and "" or "px") or "0"); end
    for _, sKey in ipairs({"background", "padding"}) do
        local sValue = tAttributes[sKey];
        if (sValue) then
            tData[#tData + 1] = ' data-container-'..sKey..'="'..sValue..'"';
            tCSS[#tCSS + 1] = sKey..":"..sValue..(sKey == "padding" and "px" or "");
        end
    end
    if (tAttributes.style) then tData[#tData + 1] = ' data-container-style="'..tAttributes.style..'"'; end
    if (tAttributes.glossary) then tData[#tData + 1] = ' data-container-glossary="'..tAttributes.glossary..'"'; end
    if (tAttributes.shape) then tData[#tData + 1] = ' data-container-shape="'..tAttributes.shape..'"'; end
    if (tAttributes.radius) then tData[#tData + 1] = ' data-container-radius="'..tAttributes.radius..'"'; end
    if (tAttributes.shape == "rounded") then tCSS[#tCSS + 1] = "border-radius:"..(tAttributes.radius or "16").."px";
    elseif (tAttributes.shape == "circle") then tCSS[#tCSS + 1] = "border-radius:50%"; end
    if (not tAttributes.width) then tCSS[#tCSS + 1] = "width:100%"; end
    if (tAttributes.align == "center") then tCSS[#tCSS + 1] = "margin-left:auto;margin-right:auto";
    elseif (tAttributes.align == "right") then tCSS[#tCSS + 1] = "margin-left:auto;margin-right:0"; end
    return '<div class="manual-container"'..table.concat(tData)..' style="'..table.concat(tCSS, ";")..'">';
end

return Containers;
