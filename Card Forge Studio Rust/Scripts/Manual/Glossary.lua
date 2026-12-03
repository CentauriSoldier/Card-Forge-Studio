--[[!
@fqxn CFS.Manual.Glossary
@desc Owns the single-file glossary grammar, defaults, validation and editor serialization.
!]]

local Glossary = {};

-- GLOSSARY DEFAULTS: edit values here. The editor's insertion template and
-- missing/invalid setting fallbacks are generated from this table, not copies.
local _tDefaults = {
	{key = "alias_separator", label = "Alias Separator", value = "|"},
	{key = "auto_link_terms", label = "Automatic Links", value = false},
	{key = "hover_delay_ms", label = "Hover Delay", value = 600},
};

local function trim(sText) return sText:match("^%s*(.-)%s*$"); end
local function object() return setmetatable({}, {__jsontype = "object"}); end
local function fail(nLine, sMessage) error("Glossary line "..nLine..": "..sMessage, 0); end

function Glossary.defaults()
	local tValues = {};
	for _, tSetting in ipairs(_tDefaults) do tValues[tSetting.key] = tSetting.value; end
	return tValues;
end

function Glossary.settings(tValues)
	local tSettings = Glossary.defaults();
	for _, tSetting in ipairs(_tDefaults) do
		local vValue = tValues[tSetting.key];
		if (tSetting.key == "alias_separator") then
			if (type(vValue) == "string" and #vValue == 1 and vValue:match("%p") and not vValue:find("[%[%]%(%)\\]")) then tSettings[tSetting.key] = vValue; end
		elseif (tSetting.key == "auto_link_terms") then
			if (vValue == true or vValue == "true") then tSettings[tSetting.key] = true;
			elseif (vValue == false or vValue == "false") then tSettings[tSetting.key] = false; end
		else
			local nValue = tonumber(vValue);
			if (nValue and nValue >= 0 and nValue <= 10000 and nValue % 1 == 0) then tSettings[tSetting.key] = nValue; end
		end
	end
	return tSettings;
end

function Glossary.template(tValues)
	local tSettings = Glossary.settings(tValues or {});
	local tLines = {"[[Glossary Settings]]"};
	for _, tSetting in ipairs(_tDefaults) do tLines[#tLines + 1] = tSetting.label..": "..tostring(tSettings[tSetting.key]); end
	tLines[#tLines + 1] = "[[/Glossary Settings]]";
	return table.concat(tLines, "\n");
end

function Glossary.id(sName)
	return "glossary-"..sName:lower():gsub(".", function(sChar) return string.format("%02x", sChar:byte()); end);
end

-- Markers are standalone, outside fenced and indented code. A backslash
-- before a marker makes it ordinary definition text.
function Glossary.isSource(sName, sText)
	if (sName:lower() == "glossary.md") then return true; end
	local sFence;
	for sLine in (sText:gsub("\r\n", "\n").."\n"):gmatch("([^\n]*)\n") do
		local sRun = sLine:match("^ ? ? ?(```+)") or sLine:match("^ ? ? ?(~~~+)");
		if (sFence) then
			if (sRun and sRun:sub(1, 1) == sFence:sub(1, 1) and #sRun >= #sFence and trim(sLine) == sRun) then sFence = nil; end
		elseif (sRun) then sFence = sRun;
		elseif (sLine:match("^ ? ? ?%(%(") or sLine == "[[Glossary Settings]]") then return true; end
	end
	return false;
end

function Glossary.parse(sText)
	local tLines = {};
	for sLine in (sText:gsub("\r\n", "\n"):gsub("\r", "\n").."\n"):gmatch("([^\n]*)\n") do tLines[#tLines + 1] = sLine; end
	local tResult = {entries = object(), alternatives = object(), order = {}, settings = Glossary.defaults(), prefix = "", newline = sText:find("\r\n", 1, true) and "\r\n" or "\n"};
	local tBuffer, tPrefix, tTerms = {}, {}, {};
	local tEntry, sFence, bAliases, bSettings, nSettingsStart;
	local tSettingValues = {};
	local function flush()
		if (tEntry) then tEntry.markdown = table.concat(tBuffer, "\n"):gsub("^\n+", ""):gsub("\n+$", ""); end
		tBuffer = {};
	end
	local function term(sTerm, nLine)
		if (sTerm == "" or sTerm:find("[%z\1-\31\127]") or sTerm:find("[[", 1, true) or sTerm:find("]]", 1, true)) then fail(nLine, "use a nonempty name or alias without marker delimiters."); end
		local sKey = sTerm:lower();
		if (tTerms[sKey] and tTerms[sKey] ~= tEntry.id) then fail(nLine, "name or alias belongs to another entry: "..sTerm); end
		tTerms[sKey] = tEntry.id;
	end
	for nLine, sLine in ipairs(tLines) do
		local sTrim = trim(sLine);
		if (bSettings and sTrim:match("^%(%(")) then
			-- An unclosed settings block is invalid: use defaults, but do not
			-- swallow the entries that follow it.
			bSettings = false; tResult.settings = Glossary.defaults(); tResult.settingsEnd = nLine - 1;
		end
		if (bSettings) then
			if (sTrim == "[[/Glossary Settings]]") then
				bSettings = false; tResult.settingsEnd = nLine; tResult.settings = Glossary.settings(tSettingValues);
			else
				local sLabel, sValue = sTrim:match("^(.-):%s*(.-)%s*$");
				for _, tSetting in ipairs(_tDefaults) do if (sLabel == tSetting.label) then tSettingValues[tSetting.key] = sValue; end end
			end
		else
			local sRun = sLine:match("^ ? ? ?(```+)") or sLine:match("^ ? ? ?(~~~+)");
			local bCode = sFence ~= nil or sRun ~= nil or sLine:match("^    ") or sLine:match("^\t");
			if (sFence) then
				if (sRun and sRun:sub(1, 1) == sFence:sub(1, 1) and #sRun >= #sFence and sTrim == sRun) then sFence = nil; end
			elseif (sRun) then sFence = sRun; end
			local sName = not bCode and sTrim:match("^%(%((.-)%)%)$");
			if (not bCode and not tEntry and sTrim == "[[Glossary Settings]]") then
				if (nSettingsStart) then fail(nLine, "only one settings block is allowed."); end
				nSettingsStart = nLine; tResult.settingsStart = nLine; bSettings = true;
			elseif (sName) then
				flush(); sName = trim(sName);
				if (sName == "" or sName:find("((", 1, true) or sName:find("))", 1, true)) then fail(nLine, "invalid entry name."); end
				local sID = Glossary.id(sName);
				if (tResult.entries[sID]) then fail(nLine, "duplicate entry: "..sName); end
				tEntry = {id = sID, title = sName, line = nLine, markdown = ""};
				term(sName, nLine);
				tResult.entries[sID] = tEntry; tResult.alternatives[sID] = {}; tResult.order[#tResult.order + 1] = sID; bAliases = true;
			elseif (not bCode and sTrim:match("^%(%(")) then fail(nLine, "entry marker must be ((Name)) on its own line.");
			elseif (not bCode and bAliases and sTrim:sub(1, 2) == "[[") then
				local sAliases = sTrim:match("^%[%[(.-)%]%]$");
				if (not sAliases) then fail(nLine, "alias marker must be [[Alias One | Alias Two]]."); end
				local nStart, tSeen = 1, {};
				while (true) do
					local nNext = sAliases:find(tResult.settings.alias_separator, nStart, true);
					local sAlias = trim(sAliases:sub(nStart, nNext and nNext - 1 or #sAliases));
					if (sAlias ~= "") then
						term(sAlias, nLine);
						if (not tSeen[sAlias:lower()]) then tResult.alternatives[tEntry.id][#tResult.alternatives[tEntry.id] + 1] = sAlias; tSeen[sAlias:lower()] = true; end
					end
					if (not nNext) then break; end
					nStart = nNext + #tResult.settings.alias_separator;
				end
				bAliases = false;
			elseif (tEntry) then
				tBuffer[#tBuffer + 1] = sLine;
				if (sTrim ~= "") then bAliases = false; end
			else
				if (not bCode and sTrim:find("<!-- section: glossary", 1, true)) then fail(nLine, "use ((Entry Name)) instead of the old glossary markers."); end
				tPrefix[#tPrefix + 1] = sLine;
			end
		end
	end
	if (bSettings) then tResult.settingsEnd = #tLines; end
	flush(); tResult.prefix = table.concat(tPrefix, "\n"):gsub("\n+$", "");
	return tResult;
end

function Glossary.compose(tParts)
	local tBlocks = {};
	if (tParts.settingsStart) then tBlocks[#tBlocks + 1] = Glossary.template(tParts.settings); end
	if (tParts.prefix ~= "") then tBlocks[#tBlocks + 1] = tParts.prefix; end
	local tEntries = {};
	for _, tEntry in pairs(tParts.entries) do tEntries[#tEntries + 1] = tEntry; end
	table.sort(tEntries, function(tLeft, tRight) return tLeft.title:lower() < tRight.title:lower(); end);
	for _, tEntry in ipairs(tEntries) do
		local tAliases = tParts.alternatives[tEntry.id] or {};
		for _, sAlias in ipairs(tAliases) do
			assert(not sAlias:find(tParts.settings.alias_separator, 1, true), "Alias contains the selected separator: "..sAlias..". Choose another separator.");
		end
		tBlocks[#tBlocks + 1] = "(( "..tEntry.title.." ))"..(#tAliases > 0 and "\n[[ "..table.concat(tAliases, " "..tParts.settings.alias_separator.." ").." ]]" or "").."\n\n"..tEntry.markdown;
	end
	local sText = (table.concat(tBlocks, "\n\n").."\n"):gsub("\r\n", "\n");
	local tCheck = Glossary.parse(sText);
	assert(#tCheck.order == #tEntries, "A definition contains an unescaped entry marker. Escape it with a backslash or use a code block.");
	return (sText:gsub("\n", tParts.newline));
end

function Glossary.state(sText, sFile, sVersion)
	local tParts = Glossary.parse(sText);
	local tState = tParts.settings;
	tState.entries = tParts.entries; tState.alternatives = tParts.alternatives;
	tState.order = tParts.order; tState.version = sVersion or "";
	tState.document = {file = sFile, version = sVersion or ""};
	tState.settingsStart = tParts.settingsStart; tState.settingsEnd = tParts.settingsEnd;
	for _, tEntry in pairs(tState.entries) do tEntry.version = tState.version; tEntry.href = "#"..tEntry.id; end
	return tState;
end

return Glossary;
