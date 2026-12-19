--[[!
@fqxn CFS.Architect.APIDocs
@desc Build the offline gameplay reference from the same public comments used by the script editors.
!]]
local wx = require("wx");
local APIDocs = {};

local function escape(sText)
    return (sText:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"));
end

--[[!
@fqxn CFS.Architect.APIDocs.render
@desc Render the registered gameplay classes and their documented methods in alphabetical order.
@param table tAPI Gameplay namespace from the Architect session.
@ret string sPage Complete offline help page.
!]]
function APIDocs.render(tAPI)
    local tClasses, tPaths, tMethods = {}, {}, {};
    for sClass in pairs(tAPI) do
        tClasses[#tClasses+1] = sClass;
        tMethods[sClass] = {};
    end
    assert(#tClasses > 0, "No gameplay classes are registered.");
    table.sort(tClasses);
    for i, sClass in ipairs(tClasses) do
        tPaths[i] = _Scripts.."/Architect/API/"..sClass..".lxc";
    end
    local tDocs = require("Autocomplete").Documentation(tPaths);
    local nCount = 0;
    for sName, tDoc in pairs(tDocs) do
        local sClass, sMethod = sName:match("^CFE%.([%w_]+)%.([%w_]+)$");
        if (sClass and tMethods[sClass] and tDoc.kind == "function") then
            assert(rawtype(tAPI[sClass][sMethod]) == "function", "Unknown documented method "..sName);
            local tList = tMethods[sClass];
            tList[#tList+1] = sName;
            nCount = nCount+1;
        end
    end
    assert(nCount > 0, "No documented gameplay methods found.");
    local tPage = {[=[<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Architect API</title>
<link rel="stylesheet" href="../../../Docs/Manual%20Editor%20Guide/guide.css">
<script src="../../../Docs/Manual%20Editor%20Guide/guide.js" defer></script>
</head>
<body>
<a class="skip" href="#main">Skip to reference</a>
<div class="shell">
<aside>
<div class="brand"><div class="emblem" aria-hidden="true">&#9671;</div><div><strong>CARD FORGE</strong><small>Architect / API</small></div></div>
<label for="search">Find a class or method</label>
<input id="search" type="search" placeholder="Try draw or CFE.Time" autocomplete="off" aria-controls="results" data-empty="No matches. Try a class, method or parameter name.">
<nav aria-label="Gameplay API">
<a href="#start"><span>00</span>Overview</a>]=]};
    local function add(sHTML)
        tPage[#tPage+1] = sHTML;
    end
    local function details(sTitle, tLines)
        if (#tLines == 0) then return; end
        add("<strong>"..sTitle.."</strong><ul>");
        for _, sLine in ipairs(tLines) do add("<li>"..escape(sLine).."</li>"); end
        add("</ul>");
    end
    for i, sClass in ipairs(tClasses) do
        add(string.format('<a href="#%s"><span>%02d</span>%s</a>', sClass, i, sClass));
    end
    add([=[</nav></aside>
<main id="main">
<section id="start" data-topic="Overview">
<header class="hero"><p class="eyebrow">Card Forge Engine</p><h1>Gameplay API</h1>
<p class="lead">Choose a class or search for a method. In a script, type <code>CFE.</code> to see the available classes.</p></header>
<div class="callout warm"><strong>What does Gameplay stub mean?</strong><p>The method describes a planned operation. Calling it raises an error until the Engine implements it.</p></div>]=]);
    add("<h2>"..#tClasses.." classes and "..nCount.." methods</h2>");
    add("<table><tr><th>Class</th><th>Purpose</th><th>Methods</th></tr>");
    for _, sClass in ipairs(tClasses) do
        local tDoc = assert(tDocs[sClass], "Missing class documentation for "..sClass);
        add('<tr><td><a href="#'..sClass..'">CFE.'..sClass..'</a></td><td>'..escape(tDoc.description)..'</td><td>'..#tMethods[sClass]..'</td></tr>');
    end
    add("</table></section>");
    for _, sClass in ipairs(tClasses) do
        local sTitle = "CFE."..sClass;
        add('<section id="'..sClass..'" data-topic="'..sTitle..'" hidden>');
        add('<header class="hero"><p class="eyebrow">Gameplay API</p><h1>'..sTitle..'</h1><p class="lead">'..escape(tDocs[sClass].description)..'</p></header>');
        table.sort(tMethods[sClass]);
        for _, sName in ipairs(tMethods[sClass]) do
            local tDoc = tDocs[sName];
            add("<h2>"..sName.."</h2>");
            add("<pre><code>"..sName.."("..escape(table.concat(tDoc.parameters, ", "))..")</code></pre>");
            add("<p>"..escape(tDoc.description).."</p>");
            details("Parameters", tDoc.parameterDetails);
            details("Returns", tDoc.returns);
        end
        add("</section>");
    end
    add([=[<section id="search-view" hidden><p class="eyebrow">Architect API</p><h1>Search results</h1>
<p id="status" role="status" aria-live="polite"></p><div id="results"></div></section>
<footer aria-label="Topic navigation"><a id="previous" href="#start">Previous</a><a id="next" href="#start">Next</a></footer>
</main></div></body></html>
]=]);
    return table.concat(tPage, "\n");
end

--[[!
@fqxn CFS.Architect.APIDocs.rebuild
@desc Replace the shipped reference only after generating and writing a complete page.
@param table tAPI Registered gameplay classes.
!]]
function APIDocs.rebuild(tAPI)
    assert(DEV_MODE, "Rebuilding API docs requires development mode.");
    local sPage = APIDocs.render(tAPI);
    local pTarget = _Scripts.."/Architect/Help/API.html";
    local oTemp = wx.wxFile();
    local pTemp = wx.wxFileName.CreateTempFileName(pTarget..".", oTemp);
    oTemp:Close(); oTemp:delete();
    assert(pTemp ~= "", "Cannot create a temporary API reference.");
    local bOK, sError = pcall(function()
        local hFile = assert(io.open(pTemp, "wb"));
        local bWrite, sWriteError = hFile:write(sPage);
        local bClose, sCloseError = hFile:close();
        assert(bWrite, sWriteError);
        assert(bClose, sCloseError);
        assert(wx.wxRenameFile(pTemp, pTarget, true), "Cannot replace the Architect API reference.");
    end);
    if (not bOK) then wx.wxRemoveFile(pTemp); error(sError, 0); end
end

return APIDocs;
