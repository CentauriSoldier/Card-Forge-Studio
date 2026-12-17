--[[!
@fqxn CFS.Windows.Architect.SourceEditor
@desc Game-specific Lua source tabs hosted by Architect. Opening or checking a
    script does not execute it. Files are created only on an explicit request.
!]]
local wx = require("wx");
local Common = require("Windows.Editors.Common");
local GameEnv = require("Architect.GameEnv");
local SourceEditor = {};
local tGroups = {"Game", "Phases", "Profiles", "Objects", "Cards"};

--[[!
@fqxn CFS.Windows.Architect.SourceEditor.completion
@pulsarlua function SourceEditor.completion
@desc Read documentation for published symbols once per editor window.
@param table tEnv Gameplay globals for this session.
@ret table tSource Completion entries and their documentation.
!]]
function SourceEditor.completion(tEnv)
    local tPaths = {_Scripts.."/Globals/UserEnv.lua"};
    for sClass in pairs(tEnv.CFE) do
        tPaths[#tPaths+1] = _Scripts.."/Architect/API/"..sClass..".lxc";
    end
    local tDocs = require("Autocomplete").Documentation(tPaths);
    local tItems = GameEnv.getCompletionEntries(tEnv, tDocs);
    local tVisible = {};
    for _, tItem in ipairs(tItems) do
        local sName = tItem.name;
        tVisible[sName] = tDocs[sName] or {
            kind=tItem.kind, description="Available in the gameplay env.",
            parameters={}, parameterDetails={}, returns={},
        };
    end
    -- Include explicit public names from the same Lua files as the Game Editor.
    -- Keep game docs separate so they cannot replace built-in API help.
    local tGamePaths = {};
    for _, tFile in ipairs(require("Windows.GameEditor").files(FS.Game.Scripts, FS.Game.ENV, FS.Game.CFG)) do
        if (tFile.kind == "lua") then
            tGamePaths[#tGamePaths+1] = tFile.path;
        end
    end
    local tBuiltIns = {};
    for sName in pairs(tVisible) do tBuiltIns[sName] = true; end
    for sName, tDoc in pairs(require("Autocomplete").Documentation(tGamePaths)) do
        local sRoot = sName:match("^[%a_][%w_]*");
        if (sRoot and not tBuiltIns[sRoot] and not tVisible[sName] and tDoc.kind) then
            tVisible[sName] = tDoc;
            tItems[#tItems+1] = {name=sName, kind=tDoc.kind};
        end
    end
    table.sort(tItems, function(tLeft, tRight) return tLeft.name < tRight.name; end);
    return {items=tItems, docs=tVisible};
end

--[[!
@fqxn CFS.Windows.Architect.SourceEditor.files
@desc List the saved Lua tabs in group order without creating empty folders.
@param string pRoot Root folder for Architect scripts.
@ret table tFiles Saved files in group and name order.
!]]
local function files(pRoot)
    local tFiles = {};
    for nGroup, sGroup in ipairs(tGroups) do
        local pGroup = pRoot.."/"..sGroup;
        if (wx.wxDirExists(pGroup)) then
            local oDir = wx.wxDir(pGroup);
            assert(oDir:IsOpened(), "Cannot read "..pGroup);
            local bFound, sName = oDir:GetFirst("", wx.wxDIR_FILES);
            while (bFound) do
                if (sName:lower():match("%.lua$")) then
                    tFiles[#tFiles+1] = {name=sName, path=pGroup.."/"..sName, kind="lua", group=nGroup};
                end
                bFound, sName = oDir:GetNext();
            end
            oDir:delete();
        end
    end
    table.sort(tFiles, function(a, b)
        if (a.group ~= b.group) then return a.group < b.group; end
        return a.name:lower() < b.name:lower();
    end);
    return tFiles;
end

--[[!
@fqxn CFS.Windows.Architect.SourceEditor.create
@pulsarlua function SourceEditor.create
@desc Open the shared editor with its own saved geometry and gameplay completions.
@param any dParent Architect frame.
@param table tSession Current Architect session.
@param function fClosed Release the window reference.
@ret table tEditor Source window controls and actions.
!]]
function SourceEditor.create(dParent, tSession, fClosed)
    local pRoot = FS.Game.Scripts.."/Architect";
    --[[!
    @fqxn CFS.Windows.Architect.SourceEditor.create.newFile
    @desc Restrict names to a single Lua filename within the selected group.
        Common opens an existing file without truncating its contents.
    @param any dFrame Parent editor frame.
    @param number nGroup Script group index.
    @ret table|nil tFile File descriptor if a valid name was accepted.
    !]]
    local function newFile(dFrame, nGroup)
        local sGroup = tGroups[nGroup];
        local sName = wx.wxGetTextFromUser("Lua script name", "New script in "..sGroup, "", dFrame):trim();
        if (sName == "") then return; end
        if (not sName:lower():match("%.lua$")) then sName = sName..".lua"; end
        if (#sName <= 4 or not sName:isfilesafe() or sName:find("[/\\]")) then
            wx.wxMessageBox("Enter a filename without a folder path.", "Invalid script name", wx.wxOK, dFrame);
            return;
        end
        local pGroup = pRoot.."/"..sGroup;
        for _, pFolder in ipairs({pRoot, pGroup}) do
            assert(wx.wxDirExists(pFolder) or wx.wxMkdir(pFolder), "Cannot create "..pFolder);
        end
        return {name=sName, path=pGroup.."/"..sName, kind="lua", group=nGroup};
    end
    return Common.create(dParent, files(pRoot), "Architect Source Editor - "..tSession.game.name, {
        groups=tGroups, newFile=newFile, windowState="ArchitectSourceEditor", onClose=fClosed,
        completion=SourceEditor.completion(tSession.env), savedMessage="Architect scripts saved.",
        newBitmap=wx.wxBitmap(_Scripts.."/../Images/Controls/New.png", wx.wxBITMAP_TYPE_PNG),
    });
end

return SourceEditor;
