--[[!
@fqxn CardForgeEngine.Tests.GameLog
@desc Run with Studio Lua and the Engine root. No game files or network.
!]]
local wx = require("wx");
local root = assert(arg[1]);
package.path = root.."/?.lua;"..package.path;
local frame = wx.wxFrame(wx.NULL,wx.wxID_ANY,"Local log test",wx.wxDefaultPosition,wx.wxSize(920,620));
local function send(control,kind)
    local event=wx.wxCommandEvent(kind,control:GetId());
    event:SetEventObject(control);
    control:GetEventHandler():ProcessEvent(event);
end
local function test()
    local notify;
    local function noop() end
    package.loaded["Plugins.INI"]={GetValue=noop};
    package.loaded["Scripts.Controls.TableRenderer"]={create=function()
        return {render=noop,close=noop};
    end};
    package.loaded["Scripts.Services.CardArtwork"]={create=function(_,_,callback)
        notify=callback;
        return {preload=noop,close=function() return true; end};
    end};
    local session={
        getViewer=function() return 0; end,getSeatCount=function() return 2; end,
        getArea=function() return {name="Player",root={getChildZones=function() return {}; end}}; end,
        plan=noop,isDevelopment=function() return true; end
    };
    local page=require("Scripts.Pages.Game").create(frame,session,root);
    page.Control:SetSize(frame:GetClientSize());
    page.Control:Layout();
    local log=page.Log;
    local function seat(n)
        page.Selector:SetSelection(n);
        send(page.Selector,wx.wxEVT_COMMAND_CHOICE_SELECTED);
    end
    local function contains(s)
        return log.History:GetText():find(s,1,true);
    end
    local function chat(s)
        log.Input:ChangeValue(s);
        send(log.Input,wx.wxEVT_COMMAND_TEXT_ENTER);
    end
    assert(not log.Control:IsShown() and not log.Input:IsEnabled());
    local width=page.Canvas:GetSize():GetWidth();
    send(log.Button,wx.wxEVT_COMMAND_BUTTON_CLICKED);
    assert(log.Control:IsShown() and page.Canvas:GetSize():GetWidth()<width);
    chat("anonymous");
    assert(not contains("anonymous"));
    seat(1);
    frame:Move(-20000,-20000);
    frame:Show();
    wx.wxYield();
    page.Canvas:SetFocus();
    wx.wxYield();
    assert(log.key(wx.WXK_RETURN));
    wx.wxYield();
    assert(wx.wxWindow.FindFocus():GetId()==log.Input:GetId());
    assert(log.key(wx.WXK_ESCAPE));
    wx.wxYield();
    assert(wx.wxWindow.FindFocus():GetId()==page.Canvas:GetId());
    frame:Hide();
    chat("hello");
    log.game("Card played.");
    log.game("denied",true);
    log.Input:ChangeValue("my draft");
    notify("diagnostic");
    assert(contains("diagnostic"));
    seat(2);
    assert(not contains("denied") and not contains("diagnostic") and log.Input:GetValue()=="");
    chat("second");
    assert(contains("Card played.") and contains("hello") and contains("second"));
    assert(log.History:GetStyleAt(contains("hello")-1)==41);
    assert(log.History:GetStyleAt(contains("second")-1)==42);
    seat(1);
    assert(log.Input:GetValue()=="my draft" and contains("denied"));
    for name,text in pairs({Game="Card played.",Chat="hello",Errors="diagnostic"}) do
        local check=log.Filters[name];
        for _,enabled in ipairs({false,true}) do
            check:SetValue(enabled);
            send(check,wx.wxEVT_COMMAND_CHECKBOX_CLICKED);
            assert((contains(text)~=nil)==enabled);
        end
    end
    log.show(false);
    page.failure("Problem","test");
    assert(log.Button:GetLabel()=="Errors 1");
    seat(0);
    assert(not contains("Problem") and not log.Send:IsEnabled());
    for i=1,501 do log.game("action "..i); end
    assert(not contains("hello") and contains("action 501"));
    assert(page.dispose(noop));
    assert(loadfile(root.."/Scripts/Windows/Main.lua"));
end
local ok,reason=xpcall(test,debug.traceback);
frame:Destroy();
if (not ok) then print(reason); os.exit(1); end
print("Game log passed.");
os.exit(0);
