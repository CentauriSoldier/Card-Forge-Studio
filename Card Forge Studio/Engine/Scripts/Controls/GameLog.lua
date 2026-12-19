--[[!
@fqxn CardForgeEngine.Controls.GameLog
@desc Session-local timeline. Keep audience checks independent of display filters.
!]]
local wx = require("wx");
local GameLog = {};
local limit = 500;

-- Separate consecutive seats around the color wheel. Labels remain legible
-- without color, even when many players share a profile.
local function color(seat)
    local hue = ((seat-1)*137.507764+195)%360;
    local function channel(offset)
        local k = (hue/30+offset)%12;
        return math.floor(189-57*math.max(-1,math.min(k-3,9-k,1))+.5);
    end
    return ("#%02X%02X%02X"):format(channel(0),channel(8),channel(4));
end

local function line(value)
    return (tostring(value):gsub("[%c]+"," "):match("^%s*(.-)%s*$"));
end

function GameLog.create(parent,canvas,names,viewer,development)
    local panel = wx.wxPanel(parent,wx.wxID_ANY);
    panel:SetMinSize(wx.wxSize(310,180));
    local body = wx.wxBoxSizer(wx.wxVERTICAL);
    local filters = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local toggle = wx.wxButton(parent,wx.wxID_ANY,"Log",wx.wxDefaultPosition,wx.wxSize(86,-1));
    toggle:SetToolTip("Show or hide the game log and local chat. Press Enter on the table to chat.");
    local history = wxstc.wxStyledTextCtrl(panel,wx.wxID_ANY);
    local entries,channels,drafts = {},{},{};
    local unread,errors = 0,0;
    local input = wx.wxTextCtrl(panel,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxDefaultSize,wx.wxTE_PROCESS_ENTER);
    input:SetMaxLength(500);
    local send = wx.wxButton(panel,wx.wxID_ANY,"Send",wx.wxDefaultPosition,wx.wxDefaultSize,wx.wxBU_EXACTFIT);
    local author = wx.wxStaticText(panel,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(265,22),wx.wxST_NO_AUTORESIZE);
    local row = wx.wxBoxSizer(wx.wxHORIZONTAL);
    row:Add(input,1,wx.wxEXPAND);
    row:Add(send,0,wx.wxLEFT,4);
    body:Add(filters,0,wx.wxEXPAND+wx.wxALL,6);
    body:Add(history,1,wx.wxEXPAND);
    body:Add(author,0,wx.wxEXPAND+wx.wxALL,6);
    body:Add(row,0,wx.wxEXPAND+wx.wxLEFT+wx.wxRIGHT+wx.wxBOTTOM,6);
    panel:SetSizer(body);
    history:SetWrapMode(wxstc.wxSTC_WRAP_WORD);
    history:SetUndoCollection(false);
    history:SetMarginWidth(0,0);
    history:SetMarginWidth(1,0);
    history:SetMarginWidth(2,0);
    history:SetScrollWidth(1);
    history:SetUseHorizontalScrollBar(false);
    history:StyleSetBackground(wxstc.wxSTC_STYLE_DEFAULT,wx.wxColour("#17212B"));
    history:StyleSetForeground(wxstc.wxSTC_STYLE_DEFAULT,wx.wxColour("#E1E8EE"));
    history:StyleSetSize(wxstc.wxSTC_STYLE_DEFAULT,10);
    history:StyleClearAll();
    history:StyleSetForeground(1,wx.wxColour("#ABBBCC"));
    history:StyleSetForeground(2,wx.wxColour("#FF948A"));
    history:StyleSetBold(2,true);
    for seat=1,#names-1 do
        history:StyleSetForeground(40+seat,wx.wxColour(color(seat)));
    end
    history:SetReadOnly(true);
    local function visible(entry)
        return (entry.private==nil or entry.private==viewer) and channels[entry.channel]:GetValue();
    end
    local function append(text,style)
        local start=history:GetLength();
        history:AppendText(text);
        history:StartStyling(start);
        history:SetStyling(history:GetLength()-start,style);
    end
    local function write(entry)
        append(entry.time.."  ",1);
        append(entry.label.."  "..entry.text.."\n",entry.style);
    end
    local function rebuild()
        history:Freeze();
        history:SetReadOnly(false);
        history:ClearAll();
        for _,entry in ipairs(entries) do if (visible(entry)) then write(entry); end end
        history:SetReadOnly(true);
        history:ScrollToEnd();
        history:Thaw();
    end
    for _,name in ipairs({"Chat","Game","Errors"}) do
        local check=wx.wxCheckBox(panel,wx.wxID_ANY,name);
        check:SetValue(true);
        channels[name]=check;
        filters:Add(check,1,wx.wxALIGN_CENTER_VERTICAL);
        check:Connect(wx.wxEVT_COMMAND_CHECKBOX_CLICKED,rebuild);
    end
    local function badge()
        toggle:SetLabel(errors>0 and ("Errors "..errors) or unread>0 and ("Log "..unread) or panel:IsShown() and "Hide log" or "Log");
    end
    local function push(channel,label,message,style,private)
        local entry={time=os.date("%H:%M:%S"),channel=channel,label=line(label),text=line(message),style=style,private=private};
        entries[#entries+1]=entry;
        if (#entries>limit) then
            table.remove(entries,1);
            rebuild();
        elseif (visible(entry)) then
            local first=history:GetFirstVisibleLine();
            local bottom=history:VisibleFromDocLine(history:GetLineCount()-1);
            local follow=not panel:IsShown() or first+history:LinesOnScreen()>=bottom;
            history:SetReadOnly(false);
            write(entry);
            history:SetReadOnly(true);
            if (follow) then history:ScrollToEnd(); else history:SetFirstVisibleLine(first); end
        end
        if (not panel:IsShown() and visible(entry)) then
            unread=unread+1;
            if (channel=="Errors") then errors=errors+1; end
            badge();
        end
    end
    local function show(open,focus)
        panel:Show(open);
        parent:Layout();
        canvas:Refresh(false);
        unread,errors=0,0;
        badge();
        if (open) then history:ScrollToEnd(); end
        if (open and focus and viewer>0) then input:SetFocus(); else canvas:SetFocus(); end
    end
    local function setViewer(seat)
        assert(names[seat+1],"Unknown chat seat.");
        if (viewer>0) then drafts[viewer]=input:GetValue(); end
        viewer=seat;
        input:ChangeValue(drafts[viewer] or "");
        input:Enable(viewer>0);
        send:Enable(viewer>0);
        author:SetLabel(viewer>0 and "Local chat as "..names[viewer+1] or "Choose a seat to chat.");
        author:SetToolTip(author:GetLabel());
        rebuild();
        unread,errors=0,0;
        badge();
    end
    local function submit()
        local text=line(input:GetValue());
        if (viewer==0 or text=="") then return; end
        if (not channels.Chat:GetValue()) then channels.Chat:SetValue(true); rebuild(); end
        push("Chat",names[viewer+1],text,40+viewer);
        input:ChangeValue("");
        input:SetFocus();
    end
    input:Connect(wx.wxEVT_COMMAND_TEXT_ENTER,submit);
    send:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,submit);
    toggle:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function() show(not panel:IsShown(),false); end);
    panel:Hide();
    setViewer(viewer);
    local function game(message,private)
        push("Game",viewer>0 and "Game / "..names[viewer+1] or "Game",message,0,private and viewer or nil);
    end
    local function failure(summary,detail)
        local message=summary;
        if (development and detail) then message=message.."  "..line(detail); end
        push("Errors","Engine",message,2,viewer);
    end
    local function key(code)
        local focus=wx.wxWindow.FindFocus();
        local id=focus and focus:GetId();
        if (id==input:GetId() or id==history:GetId()) then
            if (code==wx.WXK_ESCAPE) then canvas:SetFocus(); return true; end
        elseif (id==canvas:GetId() and (code==wx.WXK_RETURN or code==wx.WXK_NUMPAD_ENTER) and not canvas:HasCapture()) then
            show(true,true);
            return true;
        end
        return false;
    end
    return {Control=panel,Button=toggle,History=history,Input=input,Send=send,Filters=channels,
        game=game,failure=failure,setViewer=setViewer,key=key,show=show};
end

return GameLog;
