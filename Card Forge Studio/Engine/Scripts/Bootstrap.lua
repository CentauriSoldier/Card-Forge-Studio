--[[!
@fqxn CardForgeEngine.Scripts.Bootstrap
@desc Minimal native wx startup shell with Studio's wxLuma available for controls. Owns the wx event loop.
    Architect launches supply a saved project and seat configuration.
!]]
local Bootstrap = {};
-- Keep the lock alive for the entire native process, including shutdown.
local _oInstance;

--[[!
@fqxn CardForgeEngine.Scripts.Bootstrap.run
@desc Opens one native application frame, or verifies startup and closes in --smoke mode.
@param string pRoot Launcher-resolved installation root.
@param table tArguments Forwarded arguments, with the executable at index zero.
!]]
function Bootstrap.run(pRoot, tArguments)
    -- Studio supplies the shared plugins. Engine keeps its renderer local.
    local pStudioPlugins = pRoot.."/../Scripts/Plugins";
    package.path = pStudioPlugins.."/?.lua;"..pStudioPlugins.."/?/init.lua;"
        ..pRoot.."/Scripts/Plugins/?.lua;"..pRoot.."/Scripts/Plugins/?/init.lua;"..package.path;
    require("LuaEx.init");
    require("CoG.load")();
    local wx = require("wx");
    local wxLuma = require("wxLuma")();

    -- Add Studio scripts after LuaEx has discovered engine classes.
    package.path = package.path..";"..pRoot.."/../Scripts/?.lua";
    local bSmoke = false;
    for _, sArgument in ipairs(tArguments) do
        bSmoke = bSmoke or sArgument == "--smoke";
    end

    wx.wxGetApp():SetAppName("Card Forge Engine");
    local sUser = wx.wxGetUserId():gsub("[^%w]",function(s)
        return string.format("_%02X",string.byte(s));
    end);
    _oInstance = wx.wxSingleInstanceChecker();
    local bLocked = _oInstance:Create("CardForgeEngine-"..sUser,wx.wxGetHomeDir());
    if (not bLocked or _oInstance:IsAnotherRunning()) then
        local sReason = bLocked and "Card Forge Engine is already running." or "Cannot check for another Engine instance.";
        if (bSmoke) then error(sReason); end
        wx.wxMessageBox(sReason,"Card Forge Engine",wx.wxOK+wx.wxICON_INFORMATION);
        return;
    end
    local oSession;
    if (tArguments[1] == "--architect") then
        local Loader = require("Scripts.Services.GameLoader");
        local bOK,v = pcall(Loader.open,tArguments[2],tArguments[3],tArguments[4],tArguments[5]);
        if (not bOK) then
            if (bSmoke) then error(v); end
            wx.wxMessageBox(tostring(v),"Cannot load saved project",wx.wxOK+wx.wxICON_ERROR);
            return;
        end
        oSession = v;
        if (tArguments[6]=="--worker") then
            require("Scripts.Services.CardArtwork").attach(tArguments[7],tonumber(tArguments[8]));
        end
    end
    local Window = require("Scripts.Windows.Main").create(pRoot, wxLuma, oSession);
    local oFrame = Window.Frame;

    local oTimer, sFailure;

    -- The native frame owns its child controls and destroys them on normal close.
    oFrame:Show(true);
    if (bSmoke) then
        oTimer = wx.wxTimer(oFrame);
        oFrame:Connect(oTimer:GetId(), wx.wxEVT_TIMER, function()
            oTimer:Stop();
            local bOK, sError = xpcall(function()
                if (oSession) then
                    -- A hidden smoke window may receive no native paint event.
                    Window.Game.render();
                    local bRendered,sReason = Window.Game.rendered();
                    assert(Window.Game.Control:IsShown() and bRendered,sReason or "Game table did not render.");
                else
                    assert(Window.Welcome.Control:IsShown(), "Welcome page was not shown.");
                    assert(not Window.Welcome.Artwork.Disposed, "Welcome artwork was disposed early.");
                end
                assert(oFrame:IsShown(), "Card Forge Engine window was not shown.");
                assert(package.searchpath("wxLuma", package.path) == pStudioPlugins.."/wxLuma/init.lua", "wxLuma did not resolve from Studio.");
                assert(type(tArguments[0]) == "string", "Launcher did not forward argv[0].");
            end, debug.traceback);
            if (not bOK) then sFailure = sError; end
            oFrame:Close();
        end);
        oTimer:Start(350, true);
    end

    wx.wxGetApp():MainLoop();
    collectgarbage("collect");
    assert(not sFailure, sFailure);
    if (bSmoke and not oSession) then
        local hResult = assert(io.open(pRoot.."/Bin/Windows/launcher-check.txt", "wb"));
        assert(hResult:write("PASS: Card Forge Engine.exe -> root init.lua -> single native frame, welcome page, bundled artwork, arguments and shutdown.\n"));
        assert(hResult:close());
    end
end

return Bootstrap;
