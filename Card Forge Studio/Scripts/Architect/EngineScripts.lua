--[[!
@fqxn CFS.Architect.EngineScripts
@desc Prepare game-wide scripts without running them. Only custom files can change order.
!]]
local wx = require("wx");
local Common = require("Windows.Editors.Common");
local Storage = require("Architect.Storage");
local EngineScripts = {};
local sPhase = "Runs for every phase before the phase's own handler and then the object handlers.";
local tGroups = {
    {"Definitions",
        {"Constants","Define fixed values shared by the whole game, such as the starting hand size."},
        {"Globals","Set up values shared across the match, such as the current round number."},
        {"Functions","Write helpers that several rules can call, such as scoring a hand."}},
    {"Engine",
        {"OnStartup","Runs after all default and custom scripts have loaded."},
        {"OnShutdown","Runs when the engine shuts down. Finish any work shared across matches."}},
    {"Game",
        {"OnGameStart","Runs once when a match begins. Use this for rules that affect the entire game."},
        {"OnGameEnd","Runs when the match ends, regardless of the outcome."},
        {"OnGameWin","Handle a win for the whole game. Use OnPlayerWin for an individual player."},
        {"OnGameLoss","Handle a loss for the whole game. One player losing need not end the match."},
        {"OnGameDraw","Handle a tied game. For taking cards from a pile, use the deck's OnDraw."},
        {"OnRoundStart","Runs once before the first turn in the round. Set the turn sequence on the Rounds tab."},
        {"OnRoundEnd","Runs once after the last scheduled turn in the round finishes."},
        {"OnTurnStart","Runs at the start of every turn, regardless of whose turn it is."},
        {"OnTurnEnd","Runs at the end of every turn."},
        {"OnPhaseStart","Phase start. "..sPhase},
        {"OnPhaseEnd","Phase end. "..sPhase}},
    {"Players",
        {"OnPlayerJoin","A player joins the match, including a player added after setup."},
        {"OnPlayerLeave","A player leaves the match."},
        {"OnPlayerDisconnect","A player loses their connection but may still return."},
        {"OnPlayerReconnect","A disconnected player returns to the match."},
        {"OnPlayerEliminated","A player is out of play. The match may continue."},
        {"OnPlayerWin","One player wins. Handle the overall result in Game."},
        {"OnPlayerLoss","One player loses. Other players may still be playing."}},
    {"Session",
        {"OnPause","The session pauses. The game clock has its own pause event."},
        {"OnResume","The session continues after a pause."},
        {"OnSave","Save match-specific state alongside the game in progress."},
        {"OnLoad","Restore state when a saved match is loaded."}},
};
local nCustom = #tGroups+1;

local function create(pFile,sText)
    local tModel = Common.model({});
    tModel.files[1] = {path=pFile, name=pFile, text=sText, missing=true, kind="lua"};
    tModel.restore(1);
end

--[[!
@fqxn CFS.Architect.EngineScripts.prepare
@desc Create missing built-ins and load the custom order as data. Never evaluate scripts here.
@param string pScripts Current game's Scripts folder.
@ret table tLibrary Ordered groups, paths and custom file actions.
!]]
function EngineScripts.prepare(pScripts)
    local pRoot = pScripts.."/Engine";
    local pCustom = pRoot.."/Custom";
    local pOrder = pRoot.."/LoadOrder.lua";
    local tLibrary = {groups={},custom=nCustom};
    local function folder(p)
        assert(wx.wxDirExists(p) or wx.wxMkdir(p), "Cannot create "..p);
    end
    folder(pRoot);
    for i,tGroup in ipairs(tGroups) do
        local pFolder = pRoot.."/"..tGroup[1];
        folder(pFolder);
        local t = {name=tGroup[1]};
        tLibrary.groups[i] = t;
        for j = 2,#tGroup do
            local sName,sHint = table.unpack(tGroup[j]);
            local p = pFolder.."/"..sName..".lua";
            if (not wx.wxFileExists(p)) then create(p,""); end
            t[#t+1] = {name=sName..".lua",path=p,kind="lua",hint=sHint};
        end
    end
    folder(pCustom);
    if (not wx.wxFileExists(pOrder)) then create(pOrder,Storage.encode({Version=1,Order={}})); end
    local tOrder = Common.model({{path=pOrder,name="LoadOrder.lua",kind="lua"}});
    local tRecord = tOrder.files[1];
    local tSaved = assert(Storage.decode(tRecord.original).Order,"Missing custom load order.");
    local tRank = {};
    for i,v in ipairs(tSaved) do tRank[v.Name:lower()] = i; end
    local tCustom = {name="Custom Scripts"};
    tLibrary.groups[nCustom] = tCustom;
    local function entry(s)
        return {name=s,path=pCustom.."/"..s,kind="lua",hint="Loads after the built-ins. Use Load Order to change when this file loads."};
    end
    local oDir = wx.wxDir(pCustom);
    assert(oDir:IsOpened(),"Cannot read "..pCustom);
    local bMore,sName = oDir:GetFirst("",wx.wxDIR_FILES);
    while (bMore) do
        if (sName:lower():match("%.lua$")) then tCustom[#tCustom+1] = entry(sName); end
        bMore,sName = oDir:GetNext();
    end
    oDir:delete();
    table.sort(tCustom,function(a,b)
        local x,y = a.name:lower(),b.name:lower();
        local i,j = tRank[x] or math.huge,tRank[y] or math.huge;
        if (i == j) then return x < y; end
        return i < j;
    end);
    local function commit(tNext)
        local tRows = {};
        for i,v in ipairs(tNext) do tRows[i] = {Name=v.name}; end
        local s = Storage.encode({Version=1,Order=tRows});
        assert(Storage.encode(Storage.decode(s)) == s,"Cannot store the custom order.");
        tRecord.text = s;
        tOrder.save();
        tCustom = tNext;
        tLibrary.groups[nCustom] = tCustom;
    end
    local function copy()
        local t = {name=tCustom.name};
        for i,v in ipairs(tCustom) do t[i] = v; end
        return t;
    end
    local function destination(s)
        s = s:trim();
        if (not s:lower():match("%.lua$")) then s = s..".lua"; end
        assert(#s > 4 and not s:find("[/\\:]") and s:isfilesafe(),"Enter a valid Lua filename without a folder.");
        local v = entry(s);
        assert(not wx.wxFileExists(v.path) and not wx.wxDirExists(v.path),"That name is already in use.");
        return v;
    end

    --[[!
    @fqxn CFS.Architect.EngineScripts.add
    @desc Create an empty file at the end of the custom list.
    @param string sName New filename.
    !]]
    function tLibrary.add(sName)
        local v,t = destination(sName),copy();
        create(v.path,"");
        t[#t+1] = v;
        commit(t);
    end

    --[[!
    @fqxn CFS.Architect.EngineScripts.rename
    @desc Rename a custom file while keeping its position.
    @param number i Custom file index.
    @param string sName New filename.
    !]]
    function tLibrary.rename(i,sName)
        local old,v,t = assert(tCustom[i]),destination(sName),copy();
        assert(wx.wxRenameFile(old.path,v.path,false),"Unable to rename "..old.name);
        t[i] = v;
        local bOK,sError = pcall(commit,t);
        if (not bOK) then
            assert(wx.wxRenameFile(v.path,old.path,false),"Could not restore the name. File retained at "..v.path);
            error(sError,0);
        end
    end

    --[[!
    @fqxn CFS.Architect.EngineScripts.remove
    @desc Remove one confirmed custom file after checking its disk contents.
    @param number i Custom file index.
    @param string sOriginal Last saved contents.
    !]]
    function tLibrary.remove(i,sOriginal)
        local old,t = assert(tCustom[i]),copy();
        assert(Common.model({old}).files[1].original == sOriginal,"File changed outside the editor. Reopen before deleting.");
        table.remove(t,i);
        local tPrevious = tCustom;
        commit(t);
        if (not wx.wxRemoveFile(old.path)) then
            commit(tPrevious);
            error("Could not delete "..old.name,0);
        end
    end

    --[[!
    @fqxn CFS.Architect.EngineScripts.reorder
    @desc Save a permutation of the custom script indices.
    @param table tIndices Original indices in new order.
    !]]
    function tLibrary.reorder(tIndices)
        local t,tSeen = copy(),{};
        assert(#tIndices == #t,"Incomplete order.");
        for i,n in ipairs(tIndices) do
            assert(tCustom[n] and not tSeen[n],"Invalid custom order.");
            tSeen[n],t[i] = true,tCustom[n];
        end
        commit(t);
    end
    return tLibrary;
end

return EngineScripts;
