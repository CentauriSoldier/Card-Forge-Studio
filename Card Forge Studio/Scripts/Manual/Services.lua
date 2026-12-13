--[[!
@fqxn CFS.Manual.Services
@desc Game-bound filesystem services for the original web editor. Browser requests name logical manual files, never arbitrary system paths. Snapshot versions retain exact original bytes for conflict-aware saves.
!]]

local wx		= require("wx");
local Documents	= require("Manual.Documents");
local Glossary	= require("Manual.Glossary");
local Services	= {};

--[[!
@fqxn CFS.Manual.Services.Functions.create
@desc Creates isolated services for one active-game window. Existing document services retain staged saves, portable filenames, file management and order maintenance. Does not change the active Studio game or card set.
@param table tContext gameName, gameRoot, manualRoot and exportRoot.
@return table tService snapshot, request and context.
!]]
function Services.create(tContext)
	local tService	= {context = tContext};
	local tVersions	= {};
	local nVersion	= 0;
	local oFolders;
	local tImageStamps = {};
	tService.revision = 1;
	local tFixed	= {
		["Content/_ORDER_.txt"] = true,
		["Config/editor-settings.json"] = true,
		["Styles/font-styles.css"] = true,
	};

	-- Watch only inputs used by this game-bound editor. Paths originate in
	-- Main's FS.Game binding; exports and application assets are not monitored.
	function tService.watch()
		assert(not oFolders, "Manual source monitoring is already active.");
		oFolders = CFS.LiveFolderRepo();
		local function changed() tService.revision = tService.revision + 1; end
		local function add(sID, pRoot, bRecursive, fFilter)
			oFolders.Add(sID, pRoot, PROCSYS_LIVE_FILE_REPO_TIMER_INTERVAL, {
				Recursive = bRecursive, IncludeDirectories = false, Filter = fFilter,
				WatchFiles = sID ~= "images", OnFileChanged = changed,
				OnError = function(_, sError) CFS.Log.Error(sError); end,
			}, changed);
		end
		local function name(pFile) return pFile:gsub("\\", "/"):match("([^/]+)$"):lower(); end
		local bOK, sError = pcall(function()
			add("content", tContext.manualRoot.."/Content", false, function(pFile)
				local sName = name(pFile); return sName:match("%.md$") ~= nil or sName == "_order_.txt";
			end);
			add("config", tContext.manualRoot.."/Config", false, function(pFile)
				return ({["editor-settings.json"] = true, ["appearance.lua"] = true})[name(pFile)] == true;
			end);
			add("styles", tContext.manualRoot, true, function(pFile) return name(pFile):match("%.css$") ~= nil; end);
			add("images", tContext.manualRoot.."/Images", true, nil);
			add("game-styles", tContext.gameRoot, false, function(pFile) return name(pFile) == "styles.ini"; end);
			add("game-config", tContext.gameRoot.."/Scripts", false, function(pFile) return name(pFile) == "cfg.lua"; end);
			oFolders.StartAll();
		end);
		if (not bOK) then oFolders.Reset(); oFolders = nil; error(sError, 0); end
	end
	-- Match Forge's image invalidation policy without reading and hashing large
	-- artwork on every text-watcher tick. Membership remains repository-owned.
	function tService.pollAssets()
		if (not oFolders) then return; end
		local tNext, bChanged = {}, false;
		for _, tEntry in ipairs(oFolders.Get("images").Entries) do
			local oFile = wx.wxFileName(tEntry.Path);
			local oTime = oFile:GetModificationTime();
			local sStamp = oTime:IsValid() and (tostring(oTime:GetTicks())..":"..tostring(oTime:GetMillisecond())..":"..oFile:GetSize():ToString()) or "missing";
			oTime:delete(); oFile:delete();
			tNext[tEntry.Path] = sStamp;
			if (tImageStamps[tEntry.Path] ~= sStamp) then bChanged = true; end
		end
		for pFile in pairs(tImageStamps) do if (not tNext[pFile]) then bChanged = true; end end
		tImageStamps = tNext;
		if (bChanged) then tService.revision = tService.revision + 1; end
	end
	function tService.close()
		if (oFolders) then oFolders.Reset(); oFolders = nil; end
		tImageStamps = {};
	end

	--[[!
	@fqxn CFS.Manual.Services.Private.Functions.fPath
	@desc Resolves only whitelisted configuration/style files or one flat Markdown filename under the bound game manual. Rejects traversal and alternate path separators.
	@param string sRelative Logical manual-relative filename.
	@return string pFile Bound native filename.
	@vis private
	!]]
	local function fPath(sRelative)
		local sChapter;
		assert(type(sRelative) == "string", "A logical manual filename is required.");
		if (not tFixed[sRelative]) then
			sChapter = sRelative:match("^Content/([^/\\]+)$");
			assert(sChapter and Documents.filename(sChapter) == sChapter, "File is outside the manual editor's supported files.");
		end
		return tContext.manualRoot.."/"..sRelative;
	end

	--[[!
	@fqxn CFS.Manual.Services.Private.Functions.fRead
	@desc Reads a supported existing file and assigns a session version only when its exact bytes change.
	@param string sRelative Logical manual-relative filename.
	@return table tRecord Text and version.
	@vis private
	!]]
	local function fRead(sRelative)
		local sText	= Documents.read(fPath(sRelative));
		local tOld	= tVersions[sRelative];
		if (not tOld or tOld.text ~= sText) then
			nVersion = nVersion + 1;
			tVersions[sRelative] = {text = sText, version = "manual-"..nVersion};
		end
		return {text = sText, version = tVersions[sRelative].version};
	end

	--[[!
	@fqxn CFS.Manual.Services.Private.Functions.fGenerateFonts
	@desc Uses the current Studio font parser to update generated CSS when game style inputs change. Copies a missing output placeholder from the application template, never creates a font collection.
	@vis private
	!]]
	local function fGenerateFonts()
		local pFile		= fPath("Styles/font-styles.css");
		local sINI		= Documents.read(tContext.gameRoot.."/Styles.ini");
		local sCFG		= Documents.read(tContext.gameRoot.."/Scripts/CFG.lua");
		local sSignature	= sINI.."\0"..sCFG;
		local sOld;
		local sCSS;
		local tWarnings;
		if (tService.fontSignature == sSignature and wx.wxFileExists(pFile) and Documents.read(pFile) == tService.fontCSS) then return; end
		if (not wx.wxFileExists(pFile)) then assert(wx.wxCopyFile(_Scripts.."/../Docs/Templates/Manual/Styles/font-styles.css", pFile, false), "Cannot install the generated font CSS placeholder."); end
		sOld = Documents.read(pFile);
		sCSS, tWarnings = require("Manual.FontCSS").generate(tContext.gameRoot, sOld);
		assert(Documents.read(tContext.gameRoot.."/Scripts/CFG.lua") == sCFG, "CFG.lua changed during generation; try again.");
		Documents.save(pFile, sOld, sCSS);
		tService.fontSignature, tService.fontWarnings, tService.fontCSS = sSignature, tWarnings, sCSS;
	end

	--[[!
	@fqxn CFS.Manual.Services.Instance.snapshot
	@desc Reads current chapters, order, glossary configuration and generated game styles. Generated game CSS is optional for a newly created game. Copies values into a transport object rather than exposing service version storage.
	@param boolean|nil bDelta Return changed versions and removed paths after a save. All source bytes are still checked for external edits.
	@return table tSnapshot Bound context and logical files, or a save delta.
	!]]
	function tService.snapshot(bDelta)
        local tPrevious = {};
        if (bDelta) then for sName, tRecord in pairs(tVersions) do tPrevious[sName] = tRecord.version; end end
		local tFiles	= {};
		local tNames	= Documents.list(tContext.manualRoot);
		if (CFS and CFS.FontStyle) then fGenerateFonts(); end
		for _, sName in ipairs(tNames) do tFiles["Content/"..sName] = fRead("Content/"..sName); end
		for sRelative in pairs(tFixed) do
			if (wx.wxFileExists(fPath(sRelative))) then tFiles[sRelative] = fRead(sRelative); end
		end
        local sAppearance = require("Manual.Appearance").css(tContext.manualRoot, ".manual-appearance", tContext.manualURL:gsub("/$", "").."/Images/", tService.appearanceDraft, tService.fontCSS);
        local bCatalog, tCatalog = pcall(require("Manual.ImagePaths").catalog, tContext);
        local tSnapshot = {imageCatalog = bCatalog and tCatalog or nil, imagePathError = not bCatalog and tostring(tCatalog) or "", appearanceCSS = sAppearance, context = tContext, files = tFiles, fontCurrent = tService.fontSignature ~= nil, fontWarnings = tService.fontWarnings or {}};
		local sGlossary;
		for _, sName in ipairs(tNames) do
			if (Glossary.isSource(sName, tFiles["Content/"..sName].text)) then
				if (sGlossary) then tSnapshot.glossaryError = "More than one glossary file was found: "..sGlossary.." and "..sName; break; end
				sGlossary = sName;
			end
		end
		local tRecord = sGlossary and tFiles["Content/"..sGlossary];
		local bParsed, tGlossary = pcall(Glossary.state, tRecord and tRecord.text or "", sGlossary or "glossary.md", tRecord and tRecord.version or "");
		if (not bParsed) then
			tSnapshot.glossaryError = tostring(tGlossary);
			tGlossary = Glossary.state("", sGlossary or "glossary.md", tRecord and tRecord.version or "");
		end
		tGlossary.missing = not tRecord;
		tSnapshot.glossary = tGlossary;
		tSnapshot.glossaryDefaults = Glossary.defaults();
		tSnapshot.glossaryTemplate = Glossary.template();
		-- An empty string explicitly clears a prior parse error in delta snapshots.
		tSnapshot.glossaryError = tSnapshot.glossaryError or "";
        if (bDelta) then
            tSnapshot.context = nil; tSnapshot.removed = {};
            for sName in pairs(tPrevious) do
                if (not tFiles[sName]) then tSnapshot.removed[#tSnapshot.removed + 1] = sName; tVersions[sName] = nil; end
            end
            for sName, tRecord in pairs(tFiles) do if (tPrevious[sName] == tRecord.version) then tFiles[sName] = nil; end end
            if (tService.appearanceCSS == sAppearance) then tSnapshot.appearanceCSS = nil; end
        end
        tService.appearanceCSS = sAppearance;
        return tSnapshot;
	end

	--[[!
	@fqxn CFS.Manual.Services.Instance.request
	@desc Dispatches supported filesystem operations. Batch writes validate every version and original before the first mutation, then roll back completed writes if a later write fails. File-management requests also update order through Documents.change. Unsupported operations report errors rather than claiming success.
	@param table tRequest Action with operation-specific fields.
	@return table tResult Action result with a full snapshot for navigation or changed records for a successful write batch.
	!]]
	function tService.request(tRequest)
		local sAction	= tRequest.action;
		local tWrites	= {};
		local tDone		= {};
		local bOK;
		local sError;
		if (sAction == "draft-state") then tService.dirty = tRequest.dirty == true; return {ok = true}; end
		if (sAction == "remember-page") then
			local sFile = Documents.filename(tRequest.file);
			assert(sFile == tRequest.file and tVersions["Content/"..sFile], "Choose an existing manual page.");
			tService.rememberPage(sFile);
			return {ok = true};
		end
		if (sAction == "editor-options") then
			return {ok = true, keybindings = CFS.Keybinds.Snapshot(), lineNumbers = INIFile.GetValue(FS.AppCFG, "ManualEditor", "LineNumbers") == "1"};
		end
		if (sAction == "snapshot") then return {ok = true, snapshot = tService.snapshot()}; end
		if (sAction == "full-preview") then
			local tNames, sOrder = Documents.order(tContext.manualRoot);
			local tSnapshot = tService.snapshot();
			assert(tSnapshot.glossaryError == "", tSnapshot.glossaryError);
			assert(tSnapshot.files["Content/_ORDER_.txt"].text == sOrder, "Document order changed while preparing Full Preview. Try again.");
			local tData = {context = {gameName = tContext.gameName, gameRoot = tContext.gameRoot, manualRoot = tContext.manualRoot}, chapters = {}, gameCSS = tSnapshot.files["Styles/font-styles.css"] and tSnapshot.files["Styles/font-styles.css"].text or ""};
			local tIncluded = {};
			for _, sName in ipairs(tNames) do
				local tRecord = tSnapshot.files["Content/"..sName];
				assert(tRecord, "The manual file list changed while preparing Full Preview. Try again.");
				tData.chapters[#tData.chapters + 1] = {name = sName, text = tRecord.text};
				tIncluded["Content/"..sName] = true;
			end
			for sPath in pairs(tSnapshot.files) do
				assert(not sPath:match("^Content/.*%.[mM][dD]$") or tIncluded[sPath], "The manual file list changed while preparing Full Preview. Try again.");
			end
			local sHTML = require("Manual.Document").build(tData, "web", {});
			return {ok = true, html = sHTML, imageCatalog = tData.context.imageCatalog, appearanceCSS = tSnapshot.appearanceCSS, fontCSS = tData.gameCSS};
		end
		if (sAction == "glossary-parse") then
			assert(type(tRequest.content) == "string" and #tRequest.content <= 4000000, "Invalid glossary contents.");
			return {ok = true, glossary = Glossary.state(tRequest.content, "glossary.md", "")};
		end
		if (sAction == "glossary-edit") then
			local tSnapshot = tService.snapshot();
			assert(tSnapshot.glossaryError == "", tSnapshot.glossaryError);
			local tState = tSnapshot.glossary;
			assert(not tState.missing, "Create glossary.md before editing glossary entries.");
			assert(tRequest.version == tState.version, "The glossary changed. Your draft is preserved; reload before saving.");
			local sPath = "Content/"..tState.document.file;
			local tParts = Glossary.parse(tSnapshot.files[sPath].text);
			local sSelected = tRequest.entry;
			local sOperation = tRequest.operation;
			if (sOperation == "glossary-delay-save") then
				tParts.settings = Glossary.settings(tRequest); tParts.settingsStart = 1;
			elseif (sOperation == "glossary-save") then
				assert(tParts.entries[sSelected], "Choose an existing entry.");
				local tAliases = {};
				for sLine in (tRequest.alternatives.."\n"):gmatch("([^\n]*)\n") do
					local sAlias = sLine:match("^%s*(.-)%s*$"); if (sAlias ~= "") then tAliases[#tAliases + 1] = sAlias; end
				end
				tParts.alternatives[sSelected] = tAliases;
			elseif (sOperation == "glossary-delete") then
				assert(tParts.entries[sSelected], "Choose an existing entry.");
				tParts.entries[sSelected] = nil; tParts.alternatives[sSelected] = nil;
			elseif (sOperation == "glossary-content-save") then
				local sTitle = tostring(tRequest.title or ""):match("^%s*(.-)%s*$");
				assert(sTitle ~= "" and not sTitle:find("[<>%z\1-\31\127]"), "Enter a plain-text entry name.");
				local tPrevious = tParts.entries[sSelected];
				assert(sSelected == "" or tPrevious, "Choose an existing entry.");
				local sNext = Glossary.id(sTitle);
				assert(not tParts.entries[sNext] or sNext == sSelected, "An entry already uses that name.");
				local tAliases = tParts.alternatives[sSelected] or {};
				if (tPrevious and tPrevious.title ~= sTitle) then tAliases[#tAliases + 1] = tPrevious.title; end
				tParts.entries[sSelected] = nil; tParts.alternatives[sSelected] = nil;
				tParts.entries[sNext] = {id = sNext, title = sTitle, markdown = tRequest.content};
				tParts.alternatives[sNext] = tAliases; sSelected = sNext;
			else error("Unknown glossary edit operation."); end
			local sText = Glossary.compose(tParts);
			local tResult = tService.request({action = "write-batch", files = {{path = sPath, text = sText, version = tRequest.version}}});
			tResult.glossary = tResult.delta.glossary; tResult.entry_id = sSelected;
			tResult.version = tResult.glossary.version; tResult.source_content = sText; tResult.message = "Glossary saved.";
			return tResult;
		end
		if (sAction == "live-snapshot") then
			return {ok = true, snapshot = tService.snapshot(), revision = tService.revision};
		end
		if (sAction == "documents") then
			local sRelative	= "Content/"..Documents.filename(tRequest.name);
			local tOld		= tVersions[sRelative];
			local sSelected;
			assert(tRequest.operation == "create" or (tOld and tOld.version == tRequest.version), "The chapter version changed. Reload before continuing.");
			sSelected = Documents.change(tContext.manualRoot, tRequest.operation, tRequest.name, tRequest.newName, tOld and tOld.text);
			if (tRequest.operation ~= "create") then tVersions[sRelative] = nil; end
			return {ok = true, selected = sSelected, snapshot = tService.snapshot()};
		end
		assert(sAction == "write-batch", "This editor operation has not been connected to Lua yet.");
		assert(type(tRequest.files) == "table" and #tRequest.files > 0, "No files were supplied for saving.");
		for _, tFile in ipairs(tRequest.files) do
			local pFile	= fPath(tFile.path);
			local tOld	= tVersions[tFile.path];
			assert(not tWrites[tFile.path], "The same file was supplied twice.");
			assert(type(tFile.text) == "string" and #tFile.text <= 4000000, "Invalid manual file contents.");
			assert(tOld and tOld.version == tFile.version and Documents.read(pFile) == tOld.text, "A manual file changed outside this editor. Your draft is preserved; reload before saving.");
			if (Glossary.isSource(tFile.path:match("([^/]+)$"), tFile.text)) then Glossary.parse(tFile.text); end
			tWrites[tFile.path] = {path = pFile, old = tOld.text, text = tFile.text};
		end

		--[[!
		@fqxn CFS.Manual.Services.Private.Functions.fCommit
		@desc Applies preflighted file writes and records each successful replacement for rollback.
		@vis private
		!]]
		local function fCommit()
			for _, tFile in pairs(tWrites) do
				Documents.save(tFile.path, tFile.old, tFile.text);
				tDone[#tDone + 1] = tFile;
			end
		end
		bOK, sError = pcall(fCommit);
		if (not bOK) then
			for nIndex = #tDone, 1, -1 do
				local tFile = tDone[nIndex];
				local bRestored, sRestore = pcall(Documents.save, tFile.path, tFile.text, tFile.old);
				if (not bRestored) then sError = tostring(sError).." Rollback requires review: "..tostring(sRestore); end
			end
			error(sError, 2);
		end
		return {ok = true, delta = tService.snapshot(true)};
	end
	return tService;
end

return Services;
