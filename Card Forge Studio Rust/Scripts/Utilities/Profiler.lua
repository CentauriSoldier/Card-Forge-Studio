--[[!
@fqxn CFS.Utilities.Profiler
@desc Opt-in wall-clock profiling with nested inclusive/self timings and an on-demand native results window. No hooks, timers, file writes or recording are installed automatically. Temporary application instrumentation must be removed after each profiling exercise; this reusable module remains.
!]]
local wx        = require("wx");
local Profiler  = {};
local _bActive  = false;
local _tRecords = {};
local _tStack   = {};
local _oClock   = wx.wxStopWatch();
local _dFrame, _oList, _oState;

local function record(sName, nElapsed, nSelf, bFailed)
    local tRecord = _tRecords[sName];
    if (not tRecord) then
        tRecord = {name = sName, calls = 0, total = 0, self = 0, maximum = 0, failures = 0};
        _tRecords[sName] = tRecord;
    end
    tRecord.calls = tRecord.calls + 1;
    tRecord.total = tRecord.total + nElapsed;
    tRecord.self = tRecord.self + nSelf;
    tRecord.maximum = math.max(tRecord.maximum, nElapsed);
    if (bFailed) then tRecord.failures = tRecord.failures + 1; end
end

--[[!
@fqxn CFS.Utilities.Profiler.snapshot
@desc Returns independent records sorted by inclusive time, descending. Millisecond timings include called scopes; self time subtracts nested measured scopes. Totals across overlapping scopes must not be added as elapsed time.
!]]
function Profiler.snapshot()
    local tResult = {};
    for _, tRecord in pairs(_tRecords) do
        local tCopy = {};
        for sKey, vValue in pairs(tRecord) do tCopy[sKey] = vValue; end
        tCopy.mean = tCopy.total / tCopy.calls;
        tResult[#tResult + 1] = tCopy;
    end
    table.sort(tResult, function(a, b)
        if (a.total == b.total) then return a.name < b.name; end
        return a.total > b.total;
    end);
    return tResult;
end

local function refresh()
    if (not _dFrame) then return; end
    _oState:SetLabel(_bActive and "Recording. Refresh to display the latest results." or "Stopped. Results are retained in memory.");
    _oList:Freeze(); _oList:DeleteAllItems();
    for nIndex, tRecord in ipairs(Profiler.snapshot()) do
        _oList:InsertItem(nIndex - 1, tRecord.name);
        local tValues = {tRecord.calls, tRecord.total, tRecord.self, string.format("%.2f", tRecord.mean), tRecord.maximum, tRecord.failures};
        for nColumn, vValue in ipairs(tValues) do _oList:SetItem(nIndex - 1, nColumn, tostring(vValue)); end
    end
    _oList:Thaw();
end

--[[!
@fqxn CFS.Utilities.Profiler.clear
@desc Clears completed records. Rejects clearing while a measured call is active.
!]]
function Profiler.clear()
    assert(#_tStack == 0, "Cannot clear an active profiling scope.");
    _tRecords = {};
    refresh();
end

--[[!
@fqxn CFS.Utilities.Profiler.start
@desc Enables recording, retaining existing results. Call clear before starting a new comparison.
!]]
function Profiler.start()
    assert(#_tStack == 0, "Cannot start within a profiling scope.");
    _bActive = true;
    refresh();
end

--[[!
@fqxn CFS.Utilities.Profiler.stop
@desc Disables recording and refreshes the results window. Rejects stopping within a measured call.
!]]
function Profiler.stop()
    assert(#_tStack == 0, "Cannot stop within a profiling scope.");
    _bActive = false;
    refresh();
end

--[[!
@fqxn CFS.Utilities.Profiler.measure
@desc Times a synchronous function when enabled, preserving all return values and rethrowing the original error value. Failed calls are recorded. Scopes must not yield across coroutines. Disabled calls pass directly through without allocating a result table.
@param string sName Stable scope label.
@param function fAction Function to invoke with the remaining arguments.
!]]
function Profiler.measure(sName, fAction, ...)
    if (not _bActive) then return fAction(...); end
    assert(type(sName) == "string" and sName ~= "", "A profiling scope needs a name.");
    assert(type(fAction) == "function", "A profiling scope needs a function.");
    local tScope = {started = _oClock:Time(), children = 0};
    _tStack[#_tStack + 1] = tScope;
    local tResult = table.pack(pcall(fAction, ...));
    local nElapsed = _oClock:Time() - tScope.started;
    _tStack[#_tStack] = nil;
    local tParent = _tStack[#_tStack];
    if (tParent) then tParent.children = tParent.children + nElapsed; end
    record(sName, nElapsed, math.max(0, nElapsed - tScope.children), not tResult[1]);
    if (not tResult[1]) then error(tResult[2], 0); end
    return table.unpack(tResult, 2, tResult.n);
end

--[[!
@fqxn CFS.Utilities.Profiler.wrap
@desc Returns a temporary measuring wrapper. The caller owns installing and restoring its original function; no global hooks are installed here.
!]]
function Profiler.wrap(sName, fAction)
    assert(type(fAction) == "function", "A profiling wrapper needs a function.");
    return function(...) return Profiler.measure(sName, fAction, ...); end;
end

--[[!
@fqxn CFS.Utilities.Profiler.record
@desc Records an externally measured wall-clock interval in milliseconds while enabled. Useful for event-to-paint latency. Such intervals may overlap measured scopes and have no inferred self time.
!]]
function Profiler.record(sName, nElapsed)
    if (not _bActive) then return; end
    assert(type(sName) == "string" and sName ~= "", "A profiling interval needs a name.");
    assert(type(nElapsed) == "number" and nElapsed >= 0 and nElapsed < math.huge, "Invalid profiling interval.");
    record(sName, nElapsed, 0, false);
end

--[[!
@fqxn CFS.Utilities.Profiler.show
@desc Creates or raises the optional results window. Refresh is manual so collecting timings does not schedule extra UI work. Closing hides the window and stops recording. Does not install application instrumentation.
!]]
function Profiler.show()
    if (not _dFrame) then
        _dFrame = wx.wxFrame(wx.NULL, wx.wxID_ANY, "Card Forge Studio - Profiling", wx.wxDefaultPosition, wx.wxSize(920, 520));
        _dFrame:SetMinSize(wx.wxSize(640, 300));
        local dPanel = wx.wxPanel(_dFrame, wx.wxID_ANY);
        local oLayout = wx.wxBoxSizer(wx.wxVERTICAL);
        _oState = wx.wxStaticText(dPanel, wx.wxID_ANY, "");
        oLayout:Add(_oState, 0, wx.wxALL, 8);
        local oHelp = wx.wxStaticText(dPanel, wx.wxID_ANY, "Milliseconds. Total includes nested scopes; Self excludes them. Overlapping totals are not additive.\nRecording requires explicit profiling hooks. This window does not instrument the application.");
        oLayout:Add(oHelp, 0, wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 8);
        local oButtons = wx.wxBoxSizer(wx.wxHORIZONTAL);
        for _, tButton in ipairs({{"Start", Profiler.start}, {"Stop", Profiler.stop}, {"Refresh", refresh}, {"Clear", Profiler.clear}}) do
            local oButton = wx.wxButton(dPanel, wx.wxID_ANY, tButton[1]);
            local fAction = tButton[2];
            oButton:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, function() if (#_tStack == 0) then fAction(); end; end);
            oButtons:Add(oButton, 0, wx.wxRIGHT, 8);
        end
        oLayout:Add(oButtons, 0, wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 8);
        _oList = wx.wxListCtrl(dPanel, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize, wx.wxLC_REPORT + wx.wxLC_SINGLE_SEL);
        for nColumn, sLabel in ipairs({"Scope", "Calls", "Total ms", "Self ms", "Mean ms", "Max ms", "Failures"}) do
            _oList:InsertColumn(nColumn - 1, sLabel, nColumn == 1 and wx.wxLIST_FORMAT_LEFT or wx.wxLIST_FORMAT_RIGHT, nColumn == 1 and 340 or 80);
        end
        oLayout:Add(_oList, 1, wx.wxEXPAND + wx.wxLEFT + wx.wxRIGHT + wx.wxBOTTOM, 8);
        dPanel:SetSizer(oLayout);
        _dFrame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
            _bActive = false;
            if (oEvent:CanVeto()) then _dFrame:Hide(); oEvent:Veto();
            else _dFrame:Destroy(); _dFrame, _oList, _oState = nil, nil, nil; end
        end);
    end
    refresh(); _dFrame:Show(true); _dFrame:Raise();
    return _dFrame;
end

return Profiler;