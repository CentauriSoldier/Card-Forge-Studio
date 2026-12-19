--[[!
@fqxn CFS.Windows.Architect.Turns
@desc Author named turns from recurring phases and assign them on Profiles.
!]]
local wx = require("wx");
local Turns = {};

--[[!
@fqxn CFS.Windows.Architect.Turns.create
@desc Keep the selected turn independent of the current profile assignment.
!]]
function Turns.create(oTabs,tLayout,oAssignment,fCurrent,fChanged,fDuplicate)
    local t = tLayout.turns;
    local d = wx.wxScrolledWindow(oTabs,wx.wxID_ANY);
    d:SetScrollRate(8,8);
    local oBody = wx.wxBoxSizer(wx.wxVERTICAL);
    local function add(o,n)
        oBody:Add(o,n or 0,wx.wxEXPAND+wx.wxLEFT+wx.wxRIGHT+wx.wxTOP,6);
        return o;
    end
    local function button(oBar,sName,sTip)
        local o = wx.wxButton(d,wx.wxID_ANY,sName,wx.wxDefaultPosition,wx.wxDefaultSize,wx.wxBU_EXACTFIT);
        o:SetToolTip(sTip);
        oBar:Add(o,1,wx.wxRIGHT,2);
        return o;
    end
    add(wx.wxStaticText(d,wx.wxID_ANY,"Turns   /   Assign on Profiles"));
    local oList = add(wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(140,90),{},wx.wxLB_HSCROLL),1);
    local oBar = add(wx.wxBoxSizer(wx.wxHORIZONTAL));
    local oNew = button(oBar,"New","Create an empty turn. Add phases below.");
    local oCopy = fDuplicate(d,oBar,"Copy the sequence and reuse the same phases.");
    local oRename = button(oBar,"Rename","Keep all profile assignments.");
    local oDelete = button(oBar,"Delete","Delete an unused turn. The phases stay in the library.");
    add(wx.wxStaticLine(d,wx.wxID_ANY));
    add(wx.wxStaticText(d,wx.wxID_ANY,"Phase order"));
    local oOrder = add(wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(140,110),{},wx.wxLB_HSCROLL),1);
    local oPick = add(wx.wxChoice(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(140,-1),{}));
    oPick:SetToolTip("Create phases on the Phases tab. Setup runs once before the first round.");
    local oActions = add(wx.wxBoxSizer(wx.wxHORIZONTAL));
    local oAdd = button(oActions,"Add","Append the selected phase. A phase can occur more than once.");
    local oRemove = button(oActions,"Remove","Remove this step only.");
    local oUp = button(oActions,"Up","Run this step earlier.");
    local oDown = button(oActions,"Down","Run this step later.");
    oBody:AddSpacer(6);
    d:SetSizer(oBody);
    oTabs:AddPage(d,"Turns",false);
    oTabs:SetPageToolTip(oTabs:GetPageCount()-1,"Choose which phases run and in what order. Assign a turn on Profiles. Rounds decides who acts next.");
    local bLoading = false;

    local function assignment()
        local a = fCurrent();
        oAssignment:Clear();
        oAssignment:Append("All phases");
        local n = 0;
        for i,v in ipairs(t.list) do
            oAssignment:Append(v.name);
            if (a.turn == v) then n = i; end
        end
        oAssignment:SetSelection(a.shared and -1 or n);
        oAssignment:Enable(not a.shared);
    end

    local function refresh(i,j)
        bLoading = true;
        i = math.min(#t.list,math.max(1,i or oList:GetSelection()+1));
        local v = t.list[i];
        oList:Clear();
        for _,r in ipairs(t.list) do oList:Append(r.name); end
        if (v) then oList:SetSelection(i-1); end
        local n = oPick:GetSelection();
        oPick:Clear();
        for _,o in ipairs(tLayout.phases) do if (not o.isSetup()) then oPick:Append(o.getName()); end end
        if (oPick:GetCount() > 0) then oPick:SetSelection(math.max(0,math.min(n,oPick:GetCount()-1))); end
        oOrder:Clear();
        if (v) then
            for k,o in ipairs(v.phases) do oOrder:Append(k..".  "..o.getName()); end
        end
        j = math.min(j or 1,oOrder:GetCount());
        if (j > 0) then oOrder:SetSelection(j-1); end
        for _,o in ipairs({oCopy,oRename,oDelete}) do o:Enable(v ~= nil); end
        oPick:Enable(v ~= nil and oPick:GetCount() > 0);
        oAdd:Enable(v ~= nil and oPick:GetCount() > 0);
        oRemove:Enable(j > 0);
        oUp:Enable(j > 1);
        oDown:Enable(j > 0 and j < oOrder:GetCount());
        assignment();
        bLoading = false;
    end

    local function edit(oEvent)
        if (bLoading) then return; end
        local i,j = oList:GetSelection()+1,oOrder:GetSelection()+1;
        local v,n = t.list[i],oEvent:GetId();
        if (n == oDelete:GetId()) then
            if (wx.wxMessageBox("Delete "..v.name.."?","Delete Turn",wx.wxYES_NO+wx.wxNO_DEFAULT,d) ~= wx.wxYES) then return; end
            local ok,s = pcall(t.remove,i);
            if (not ok) then wx.wxMessageBox(tostring(s),"Turn",wx.wxOK,d); return; end
        elseif (n == oNew:GetId() or n == oRename:GetId() or n == oCopy:GetId()) then
            local bCopy,bRename = n == oCopy:GetId(),n == oRename:GetId();
            local sName = wx.wxGetTextFromUser("Turn name",bCopy and "Duplicate Turn" or bRename and "Rename Turn" or "New Turn",
                bCopy and v.name.." Copy" or bRename and v.name or "",d);
            if (sName == "") then return; end
            local ok,s = pcall(t.define,sName,bRename and v,bCopy and v);
            if (not ok) then wx.wxMessageBox(tostring(s),"Turn",wx.wxOK,d); return; end
            if (not bRename) then i,j = #t.list,1; end
        elseif (n == oAdd:GetId()) then
            j = #v.phases+1;
            v.phases[j] = tLayout.phases[oPick:GetSelection()+2];
        elseif (n == oRemove:GetId()) then
            table.remove(v.phases,j);
        else
            local k = j+(n == oUp:GetId() and -1 or 1);
            v.phases[k],v.phases[j] = v.phases[j],v.phases[k];
            j = k;
        end
        refresh(i,j);
        fChanged();
    end
    for _,o in ipairs({oNew,oCopy,oRename,oDelete,oAdd,oRemove,oUp,oDown}) do
        o:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,edit);
    end
    oList:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,function() if (not bLoading) then refresh(); end end);
    oOrder:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,function()
        if (not bLoading) then refresh(nil,oOrder:GetSelection()+1); end
    end);
    oAssignment:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,function()
        if (bLoading or fCurrent().shared) then return; end
        fCurrent().turn = t.list[oAssignment:GetSelection()];
        fChanged();
    end);
    refresh();
    return {refresh=refresh,assignment=assignment,list=oList,order=oOrder,pick=oPick,add=oAdd,up=oUp,down=oDown,
        remove=oRemove,duplicate=oCopy};
end

return Turns;
