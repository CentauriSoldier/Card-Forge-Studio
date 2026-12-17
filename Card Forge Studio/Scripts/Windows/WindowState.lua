--[[!
@fqxn CFS.Windows.WindowState
@desc
<section aria-label="WindowState overview">
<div style="padding:1.6rem;border:1px solid var(--border);border-radius:16px;background:linear-gradient(135deg,var(--surface-raised),var(--surface));margin-bottom:1.5rem"><p style="margin:0;color:var(--accent);font-weight:700;letter-spacing:.08em">CARD FORGE STUDIO · OVERVIEW</p><h2 style="margin:.5rem 0">WindowState</h2><p style="font-size:1.15rem;margin:0">WindowState remembers useful native-window choices outside game folders.</p></div>
<h3>How it fits into your work</h3><p>Registered windows restore supported geometry and visibility policies when opened again.</p>
<h3>Explore the connected parts</h3><p>These topics explain the nearby pieces of the workflow. Follow a card to see the part it plays.</p><div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,240px),1fr));gap:1rem;margin:1rem 0">
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.Main">Main</a></h3><p style="margin:0">The main Studio window connects your project, preview, and editing tools.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.LoadGame">LoadGame</a></h3><p style="margin:0">The game chooser presents projects as easy-to-scan logo cards.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.LoadCardSet">LoadCardSet</a></h3><p style="margin:0">The card-set chooser presents the active game's sets as logo cards.</p></article>
<article style="padding:1.2rem;border:1px solid var(--border);border-radius:14px;background:var(--surface-raised);min-width:0"><h3 style="margin:0 0 .6rem;color:var(--accent)"><a href="#CFS.Windows.Options">Options</a></h3><p style="margin:0">Options puts application preferences and project information in one place.</p></article>
</div>
<aside style="padding:1rem 1.2rem;border-left:4px solid var(--accent);background:var(--surface);border-radius:0 10px 10px 0;margin:1.5rem 0"><strong>Good to know</strong><p style="margin:.4rem 0 0">Different windows can use different policies; not every dialog restores its screen position.</p></aside>
<p style="color:var(--muted)">Ready for the details? The child entries in the navigation describe individual methods, inputs, and results.</p>
</section>
!]]

-- Shared native window geometry, stored in the main application configuration.
local wx = require("wx");
local WindowState = {};
local _tPolicies = {};
local _tWindows = {};
local _bRaising = false;
local _nModalDepth = 0;

--[[!
@fqxn CFS.Windows.WindowState.Functions.showModal
@desc Keeps the owner in the normal window group but suppresses group raising during the modal loop and owner reactivation.
@param any dDialog Owned settings dialog.
!]]
function WindowState.showModal(dDialog)
    _nModalDepth = _nModalDepth + 1;
    local bOK, vResult = pcall(dDialog.ShowModal, dDialog);
    _nModalDepth = _nModalDepth - 1;
    if (not bOK) then error(vResult, 0); end
    return vResult;
end

--[[!
@fqxn CFS.Windows.WindowState.Functions.getRaiseTogether
@pulsarlua function WindowState.getRaiseTogether
@desc Reads the preference controlling whether native windows are raised together.
!]]
function WindowState.getRaiseTogether()
    return INIFile.GetValue(FS.AppCFG, "Settings", "RaiseAllWindows") == "1";
end

--[[!
@fqxn CFS.Windows.WindowState.Functions.setRaiseTogether
@pulsarlua function WindowState.setRaiseTogether
@desc Persists the Boolean preference for raising native windows together.
@param any bEnabled Enabled.
!]]
function WindowState.setRaiseTogether(bEnabled)
    assert(type(bEnabled) == "boolean", "Window raising requires a Boolean value.");
    INIFile.SetValue(FS.AppCFG, "Settings", "RaiseAllWindows", bEnabled and "1" or "0");
end

--[[!
@fqxn CFS.Windows.WindowState.Functions.raiseOthers
@pulsarlua function WindowState.raiseOthers
@desc Raises enabled, shown, non-minimized registered frames without activating them, preserves their original window styles, and keeps the selected frame in front.
@param any dWindow Window.
!]]
function WindowState.raiseOthers(dWindow)
    if (_nModalDepth > 0 or _bRaising or not dWindow:IsEnabled() or not WindowState.getRaiseTogether()) then return false; end
    _bRaising = true;

    --On Windows, Raise activates each frame and interrupts menus and grid clicks.
    --Changing the topmost flag uses SWP_NOACTIVATE; restore the original flags immediately.
    local function raiseWithoutActivating(dFrame)
        local nStyle = dFrame:GetWindowStyleFlag();
        dFrame:SetWindowStyleFlag(nStyle ~ wx.wxSTAY_ON_TOP);
        dFrame:SetWindowStyleFlag(nStyle);
    end

    for _, dOther in pairs(_tWindows) do
        if (dOther:GetId() ~= dWindow:GetId() and dOther:IsShown() and dOther:IsEnabled() and not dOther:IsIconized()) then raiseWithoutActivating(dOther); end
    end
    raiseWithoutActivating(dWindow);
    return true;
end

--[[!
@fqxn CFS.Windows.WindowState.Functions.register
@pulsarlua function WindowState.register
@desc Registers position, size, and visibility persistence policies for a named window.
@param any sName Name.
@param any tOptions Options table.
!]]
function WindowState.register(sName, tOptions)
    assert(type(tOptions.savePosition) == "boolean" and type(tOptions.saveSize) == "boolean" and type(tOptions.saveVisible) == "boolean", "Window state requires three Boolean options.");
    _tPolicies[sName] = tOptions;
end

--[[!
@fqxn CFS.Windows.WindowState.Functions.isOpen
@pulsarlua function WindowState.isOpen
@desc Reads saved visibility; returns nil when visibility is not stored or no value exists.
@param any sName Name.
@param any pFile File path.
!]]
function WindowState.isOpen(sName, pFile)
    if (_tPolicies[sName] and not _tPolicies[sName].saveVisible) then return nil; end
    pFile = pFile or FS.AppCFG;
    local oConfig = wx.wxFileConfig("", "", pFile, "", wx.wxCONFIG_USE_LOCAL_FILE);
    oConfig:DisableAutoSave();
    oConfig:SetExpandEnvVars(false);
    local sPrefix = sName == "ManualEditor" and "/ManualEditor/" or "/Windows/"..sName.."/";
    local bFound, sValue = oConfig:Read(sPrefix.."Visible", "");
    oConfig:delete();
    if (not bFound) then return nil; end
    return sValue == "1";
end

--[[!
@fqxn CFS.Windows.WindowState.Functions.bind
@pulsarlua function WindowState.bind
@desc Restores window state and binds delayed saves to native events. Returns save and close callbacks for the shared configuration.
@param any dWindow Window.
@param any sName Name.
@param any pFile File path.
!]]
function WindowState.bind(dWindow, sName, pFile)
    local tOptions = assert(_tPolicies[sName], "Register window state options before binding a window.");
    pFile = pFile or FS.AppCFG;
    local oConfig = wx.wxFileConfig("", "", pFile, "", wx.wxCONFIG_USE_LOCAL_FILE);
    oConfig:DisableAutoSave();
    oConfig:SetExpandEnvVars(false);
    local oTimer  = wx.wxTimer(dWindow, wx.wxNewId());
    local bClosed = false;
    local nWindowID = dWindow:GetId();
    local oRaiseTimer = wx.wxTimer(dWindow, wx.wxNewId());
    if (dWindow:IsKindOf(wx.wxClassInfo.FindClass("wxFrame"))) then
        _tWindows[nWindowID] = dWindow;
        dWindow:Connect(wx.wxEVT_ACTIVATE, function(oEvent)
            if (not bClosed and oEvent:GetActive() and WindowState.raiseOthers(dWindow)) then oRaiseTimer:StartOnce(100); end
            oEvent:Skip();
        end);
    end
    dWindow:Connect(oRaiseTimer:GetId(), wx.wxEVT_TIMER, function() _bRaising = false; end);
    dWindow:Connect(wx.wxEVT_DESTROY, function(oEvent)
        if (oEvent:GetId() == nWindowID) then _tWindows[nWindowID] = nil; end
        oEvent:Skip();
    end);
    local sPrefix = sName == "ManualEditor" and "/ManualEditor/" or "/Windows/"..sName.."/";

    --[[!
    @fqxn CFS.Windows.WindowState.Private.Functions.readNumber
    @desc Reads a numeric value from the current window configuration section.
    @vis private
    @param any sKey Setting or field key.
    !]]
    local function readNumber(sKey)
        local bFound, sValue = oConfig:Read(sPrefix..sKey, "");
        return bFound and tonumber(sValue) or nil;
    end

    --[[!
    @fqxn CFS.Windows.WindowState.Private.Functions.save
    @desc Persists permitted geometry, display and visibility, skipping minimized windows and preserving normal geometry while maximized.
    @vis private
    !]]
    local function save()
        if (bClosed or dWindow:IsIconized()) then return; end
        -- Other settings writers may have saved since this window opened.
        local oConfig = wx.wxFileConfig("", "", pFile, "", wx.wxCONFIG_USE_LOCAL_FILE);
        oConfig:DisableAutoSave();
        oConfig:SetExpandEnvVars(false);
        if (tOptions.savePosition) then
            local nDisplay = wx.wxDisplay.GetFromWindow(dWindow);
            if (nDisplay ~= wx.wxNOT_FOUND) then
                local oDisplay = wx.wxDisplay(nDisplay);
                oConfig:Write(sPrefix.."Display", oDisplay:GetName());
                oDisplay:delete();
            end
        end
        if (not dWindow:IsMaximized()) then
            local oPosition = dWindow:GetPosition();
            local oSize     = dWindow:GetSize();
            if (tOptions.savePosition) then
                oConfig:Write(sPrefix.."X", tostring(oPosition:GetX()));
                oConfig:Write(sPrefix.."Y", tostring(oPosition:GetY()));
            end
            if (tOptions.saveSize) then
                oConfig:Write(sPrefix.."Width", tostring(oSize:GetWidth()));
                oConfig:Write(sPrefix.."Height", tostring(oSize:GetHeight()));
            end
        end
        if (tOptions.saveVisible) then oConfig:Write(sPrefix.."Visible", dWindow:IsShown() and "1" or "0"); end
        if (tOptions.saveSize) then oConfig:Write(sPrefix.."Maximized", dWindow:IsMaximized() and "1" or "0"); end
        local bSaved = oConfig:Flush();
        oConfig:delete();
        if (not bSaved) then
            require("Errors").report("Could not save window position and size to application data.");
        end
    end

    local nX      = readNumber("X");
    local nY      = readNumber("Y");
    local nWidth  = readNumber("Width");
    local nHeight = readNumber("Height");
    if (tOptions.saveSize and nWidth and nHeight and nWidth > 0 and nHeight > 0) then
        dWindow:SetSize(wx.wxSize(nWidth, nHeight));
    end
    if (tOptions.savePosition and nX and nY) then
        if (wx.wxDisplay.GetFromPoint(wx.wxPoint(nX, nY)) ~= wx.wxNOT_FOUND) then
            dWindow:Move(nX, nY);
        else
            dWindow:Centre();
        end
    end
    if (tOptions.saveSize and readNumber("Maximized") == 1) then
        -- A maximized window can move to another display without updating its normal bounds.
        -- Place it on that display before maximizing; disconnected displays fall back to primary.
        local bFound, sDisplay = oConfig:Read(sPrefix.."Display", "");
        if (tOptions.savePosition and bFound and sDisplay ~= "") then
            local nDisplay = 0;
            for nIndex = 0, wx.wxDisplay.GetCount() - 1 do
                local oDisplay = wx.wxDisplay(nIndex);
                local bMatches = oDisplay:GetName() == sDisplay;
                oDisplay:delete();
                if (bMatches) then nDisplay = nIndex; break; end
            end
            if (wx.wxDisplay.GetFromWindow(dWindow) ~= nDisplay) then
                local oDisplay = wx.wxDisplay(nDisplay);
                local oArea    = oDisplay:GetClientArea();
                local oSize    = dWindow:GetSize();
                dWindow:Move(oArea:GetX() + math.max(0, math.floor((oArea:GetWidth() - oSize:GetWidth()) / 2)),
                             oArea:GetY() + math.max(0, math.floor((oArea:GetHeight() - oSize:GetHeight()) / 2)));
                oDisplay:delete();
            end
        end
        dWindow:Maximize(true);
    end
    oConfig:delete();

    --[[!
    @fqxn CFS.Windows.WindowState.Private.Functions.changed
    @desc Schedules a delayed save for a shown, non-minimized window and propagates the native event.
    @vis private
    @param any oEvent Event.
    !]]
    local function changed(oEvent)
        if (not bClosed and dWindow:IsShown() and not dWindow:IsIconized()) then
            oTimer:StartOnce(300);
        end
        oEvent:Skip();
    end

    dWindow:Connect(wx.wxEVT_SHOW, function(oEvent)
        if (not bClosed and tOptions.saveVisible) then
            oTimer:StartOnce(300);
        end
        oEvent:Skip();
    end);
    dWindow:Connect(wx.wxEVT_MOVE, changed);
    dWindow:Connect(wx.wxEVT_SIZE, changed);
    dWindow:Connect(oTimer:GetId(), wx.wxEVT_TIMER, save);
    dWindow:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
        oTimer:Stop();
        save();
        oEvent:Skip();
    end);

    return {
        save = save,
        --[[!
        @fqxn CFS.Windows.WindowState.Private.Functions.close
        @desc Stops timers and saves final state to the application configuration.
        @vis private
        !]]
        close = function()
            if (bClosed) then return; end
            oTimer:Stop();
            oRaiseTimer:Stop();
            _tWindows[nWindowID] = nil;
            _bRaising = false;
            save();
            bClosed = true;
        end,
    };
end

return WindowState;
