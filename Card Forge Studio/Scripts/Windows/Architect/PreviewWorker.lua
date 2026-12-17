--[[!
@fqxn CFS.Windows.Architect.PreviewWorker
@desc Keeps one saved set loaded in a private Studio process for the lifetime of a builder selection.
!]]
local pRoot, sPlatform, pGame, sGame, sSet, pSession, sParent = ...;
package.path = pRoot.."/Scripts/?.lua;"..pRoot.."/Scripts/?/init.lua";
package.cpath = pRoot.."/Bin/"..sPlatform..(sPlatform == "WIN" and "/?.dll" or "/?.so")..";";
local wx = require("wx");
local oLog = wx.wxLogNull();
local nParent = assert(tonumber(sParent));

--[[!
@fqxn CFS.Windows.Architect.PreviewWorker.running
@desc Stops on a set switch, builder close or disappearance of the parent application.
!]]
local function running()
    return wx.wxFileExists(pSession.."/open") and wx.wxProcess.Exists(nParent);
end

--[[!
@fqxn CFS.Windows.Architect.PreviewWorker.copyFolder
@desc Copies saved resources once. Skips linked directories and abandons stale loads between files.
!]]
local function copyFolder(pFrom,pTo,bNested)
    assert(wx.wxMkdir(pTo));
    local oDir = wx.wxDir(pFrom);
    assert(oDir:IsOpened());
    local bFound,sName = oDir:GetFirst("",wx.wxDIR_FILES+wx.wxDIR_NO_FOLLOW);
    while (bFound) do
        assert(running());
        assert(wx.wxCopyFile(pFrom.."/"..sName,pTo.."/"..sName,false));
        bFound,sName = oDir:GetNext();
    end
    if (bNested) then
        bFound,sName = oDir:GetFirst("",wx.wxDIR_DIRS+wx.wxDIR_NO_FOLLOW);
        while (bFound) do
            assert(sName ~= "." and sName ~= "..");
            copyFolder(pFrom.."/"..sName,pTo.."/"..sName,true);
            bFound,sName = oDir:GetNext();
        end
    end
    oDir:delete();
end

--[[!
@fqxn CFS.Windows.Architect.PreviewWorker.prepare
@desc Initializes Studio against a temporary game so loading and processing cannot change the active editor session.
!]]
local function prepare()
    assert(sGame:match("^[%x%-]+$") and sSet:match("^[%x%-]+$"));
    local pPrivate = pSession.."/Games/"..sGame;
    assert(wx.wxMkdir(pSession.."/Games"));
    copyFolder(pGame,pPrivate,false);
    for _,sFolder in ipairs({"Scripts","Symbols","Fonts","Images"}) do
        if (wx.wxDirExists(pGame.."/"..sFolder)) then
            copyFolder(pGame.."/"..sFolder,pPrivate.."/"..sFolder,true);
        end
    end
    for _,sFolder in ipairs({"CSV Backup","Docs","CardSets"}) do assert(wx.wxMkdir(pPrivate.."/"..sFolder)); end
    copyFolder(pGame.."/CardSets/"..sSet,pPrivate.."/CardSets/"..sSet,true);
    local tConstants = {
        APP_NAME="Card Forge Studio", APP_CFG="Card Forge Studio.cfg", APP_PATH=pRoot,
        APP_MAJOR_VERSION="v0.", APP_BUILD_VERSION=".alpha", _AppDataLocal=pSession,
        APP_GITHUB="https://github.com/CentauriSoldier/Card-Forge-Studio",
        APP_WEBSITE="https://www.cardforge.studio/", APP_PATREON="https://www.patreon.com/CentauriSoldier",
    };
    --[[!
    @fqxn CFS.Windows.Architect.PreviewWorker.readConstant
    @desc Supplies launcher constants to the standard Studio bootstrap.
    !]]
    local function readConstant(_,sKey)
        return tConstants[sKey];
    end
    --[[!
    @fqxn CFS.Windows.Architect.PreviewWorker.writeGlobal
    @desc Protects the worker paths from accidental reassignment.
    !]]
    local function writeGlobal(tGlobal,sKey,vValue)
        assert(tConstants[sKey] == nil,"Protected launcher constant.");
        rawset(tGlobal,sKey,vValue);
    end
    setmetatable(_G,{__index=readConstant,__newindex=writeGlobal});
    require("Globals");
    CFS.Game.Refresh();
    local oGame = assert(CFS.Game.GetAll()[1]);
    CFS.Game.Activate(oGame);
    ProcSys.BindSession(require("Windows.DataSession").create());
    return ProcSys.LoadCardSet(assert(oGame.GetCardSet(sSet)));
end

--[[!
@fqxn CFS.Windows.Architect.PreviewWorker.run
@desc Draws only the requested row and publishes its PNG after Forge has closed the image.
!]]
local function run()
    local tData = prepare();
    local pRequest = pSession.."/request";
    local pImage = pSession.."/front.png";
    --[[!
    @fqxn CFS.Windows.Architect.PreviewWorker.draw
    @desc Uses the active set's original front draw callback.
    !]]
    local function draw()
        Forge.ExportPNG("front",pImage,100);
    end
    while (running()) do
        if (wx.wxFileExists(pRequest)) then
            local h = assert(io.open(pRequest,"rb"));
            local nRow = h:read("n");
            h:close();
            assert(wx.wxRemoveFile(pRequest));
            local bOK = pcall(tData.withRow,nRow,draw);
            if (bOK) then
                assert(wx.wxRenameFile(pImage,pSession.."/ready.png",false));
            else
                assert(io.open(pSession.."/failed","wb")):close();
            end
        else
            wx.wxMilliSleep(15);
        end
    end
end

local bOK,sError = xpcall(run,debug.traceback);
if (not bOK and running()) then io.stderr:write(tostring(sError),"\n"); end
if (ProcSys) then ProcSys.Shutdown(); end
os.exit(bOK and 0 or 1);
