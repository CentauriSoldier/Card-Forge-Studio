--[[!
@fqxn CFS.Windows.Architect.CardEditor
@desc Browse saved card sets without changing the active Studio set. Store behavior in the layout.
!]]
local wx = require("wx");
local Rules = require("Architect.Rules");
local Editor = {};

-- Shared controls keep card overrides and area defaults in the same units.
local function appearance(parent,style,kind,decks,inline)
    local card = kind=="Card";
    local d=inline and parent or wx.wxDialog(parent,wx.wxID_ANY,"Layout and Appearance");
    local body=inline or wx.wxBoxSizer(wx.wxVERTICAL);
    local widgets,filters={},{};
    local function field(key,label,default,help)
        local choices={};
        if (card) then choices[1]="Use area setting"; end
        for _,s in ipairs(Rules.options[key]) do choices[#choices+1]=s; end
        local o=wx.wxChoice(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(card and 162 or 280,-1),choices);
        o:SetStringSelection(style[key] or (card and choices[1] or default));
        o:SetToolTip(help);
        body:Add(wx.wxStaticText(d,wx.wxID_ANY,label),0,wx.wxLEFT+wx.wxTOP,10);
        body:Add(o,0,wx.wxALL+wx.wxEXPAND,8);
        widgets[key]=o;
    end
    local function number(key,label,default,max)
        local o=wx.wxSpinCtrl(d,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxDefaultSize,wx.wxSP_ARROW_KEYS,card and -1 or 0,max,style[key] or default);
        body:Add(wx.wxStaticText(d,wx.wxID_ANY,label),0,wx.wxLEFT+wx.wxTOP,10);
        body:Add(o,0,wx.wxALL+wx.wxEXPAND,8);
        widgets[key]=o;
    end
    if (kind=="Zone") then
        field("Border","Decorative border","None","Frame all placements in this zone.");
    elseif (not card) then
        field("Guide","Placement guide","Visible","Hiding a guide keeps its cards visible and the area active.");
    end
    if (kind=="PlayArea") then
        field("Flow","Arrange cards in","Rows","Center the cards and wrap when needed.");
        number("Capacity","Card limit (0 for as many as fit)",0,1000000);
    end
    if (card or kind=="PlayArea") then
        field("Stack","Drop onto another card","Off","Matching uses the same set and card. Custom needs a card filter or API rule.");
        for _,recipe in ipairs(decks or {}) do
            if (recipe.kind=="Acceptance") then filters[#filters+1]=recipe.name; end
        end
        if (#filters>0) then
            for _,k in ipairs({"Incoming","TargetFilter"}) do
                local choices={card and "Use area setting" or "Any card"};
                for _,name in ipairs(filters) do choices[#choices+1]=name; end
                local o=wx.wxChoice(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(card and 162 or 280,-1),choices);
                o:SetSelection(0);
                for i,name in ipairs(filters) do if (style[k]==name) then o:SetSelection(i); end end
                body:Add(wx.wxStaticText(d,wx.wxID_ANY,k=="Incoming" and "Custom incoming card" or "Custom target card"),0,wx.wxLEFT,10);
                body:Add(o,0,wx.wxALL+wx.wxEXPAND,6);
                widgets[k]=o;
            end
        end
        field("Direction","Stack direction","Right","Overlay aligns both cards exactly.");
        field("Layer","Incoming card","Above","Place the new card above or behind the target.");
        number("Spacing",card and "Offset % (-1 inherits)" or "Offset in percent of card size",card and -1 or 22,100);
    end
    if (inline) then return widgets,filters; end
    body:Add(d:CreateButtonSizer(wx.wxOK+wx.wxCANCEL),0,wx.wxALL+wx.wxEXPAND,10);
    d:SetSizerAndFit(body);
    local result;
    if (d:ShowModal()==wx.wxID_OK) then
        result={};
        for k,o in pairs(widgets) do
            if (k=="Incoming" or k=="TargetFilter") then result[k]=filters[o:GetSelection()];
            elseif (Rules.options[k]) then
                if (not card or o:GetSelection()>0) then result[k]=o:GetStringSelection(); end
            elseif (o:GetValue()>=0) then result[k]=o:GetValue(); end
        end
    end
    d:Destroy();
    return result;
end

function Editor.style(parent,zone,kind,decks)
    local result=appearance(parent,zone.getPresentation(),kind,decks);
    if (result) then zone.setPresentation(result); return true; end
end

-- One draft belongs to the window. Browser navigation never commits a layout.
function Editor.show(parent,layout)
    local browser={};
    function browser.attach(d,main,bar,layout,rules,selectEvent,change)
        local catalog=layout.session.catalog;
        local left,center=wx.wxBoxSizer(wx.wxVERTICAL),wx.wxBoxSizer(wx.wxVERTICAL);
        main:Add(left,0,wx.wxEXPAND+wx.wxRIGHT,8);
        main:Add(center,0,wx.wxEXPAND+wx.wxRIGHT,8);
        local sets=wx.wxCheckListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(180,96),{});
        local sorted={};
        for _,set in ipairs(catalog) do sorted[#sorted+1]=set; end
        table.sort(sorted,function(a,b)
            local x,y=a.name:lower(),b.name:lower();
            if (x==y) then return a.id<b.id; end
            return x<y;
        end);
        for _,set in ipairs(sorted) do sets:Append(set.name); end
        local search=wx.wxTextCtrl(d,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(180,-1));
        local list=wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(180,100),{},wx.wxLB_HSCROLL);
        left:Add(wx.wxStaticText(d,wx.wxID_ANY,"Sets (unchecked shows all)"),0,wx.wxBOTTOM,4);
        left:Add(sets,0,wx.wxEXPAND);
        left:Add(wx.wxStaticText(d,wx.wxID_ANY,"Search cards"),0,wx.wxTOP,6);
        left:Add(search,0,wx.wxEXPAND+wx.wxBOTTOM,5);
        left:Add(list,1,wx.wxEXPAND);
        local face=wx.wxChoice(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(210,-1),{"Front","Back"});
        face:SetSelection(0);
        center:Add(face,0,wx.wxEXPAND);
        local rows,current,detail,maps,loading={},nil,nil,{},false;
        local pane=wx.wxScrolledWindow(d,wx.wxID_ANY);
        pane:SetScrollRate(0,12);
        pane:SetMinSize(wx.wxSize(214,160));
        center:Add(pane,1,wx.wxEXPAND);
        local body=wx.wxBoxSizer(wx.wxVERTICAL);
        pane:SetSizer(body);
        local canvas=wx.wxPanel(pane,wx.wxID_ANY);
        body:Add(canvas,0,wx.wxEXPAND);
        local info=wx.wxStaticText(pane,wx.wxID_ANY,"");
        info:SetForegroundColour(wx.wxColour("#23618A"));
        body:Add(wx.wxStaticText(pane,wx.wxID_ANY,"Studio columns (read only)"),0,wx.wxBOTTOM,4);
        body:Add(info,1,wx.wxEXPAND+wx.wxRIGHT,6);
        local preview,columns;
        local function fit()
            local w=math.max(100,pane:GetClientSize():GetWidth()-10);
            local item=preview and preview.current();
            local image=item and (item.front or item.back);
            local ratio=image and image:GetHeight()/image:GetWidth() or 1.4;
            canvas:SetMinSize(wx.wxSize(100,math.min(340,math.floor(w*ratio)+8)));
            info:SetLabel(((columns or ""):gsub("&","&&")));
            info:Wrap(w);
            pane:FitInside();
            pane:Layout();
            canvas:Refresh();
        end
        preview=require("Windows.Architect.DeckPreview").create(nil,fit,true);
        browser.close=preview.close;
        pane:Connect(wx.wxEVT_SIZE,function(e) fit(); e:Skip(); end);
        local function request()
            if (current) then preview.selectRow(current.set,current.row,face:GetSelection()==1); end
            fit();
        end
        local mapped=wx.wxBoxSizer(wx.wxVERTICAL);
        body:Add(mapped,0,wx.wxEXPAND+wx.wxRIGHT,6);
        local mapping=wx.wxChoice(pane,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(166,-1),{});
        mapped:Add(wx.wxStaticText(pane,wx.wxID_ANY,"Mapped values"),0,wx.wxTOP,5);
        mapped:Add(mapping,0,wx.wxEXPAND);
        local fields,tabs={},{};
        local event="OnPlay";
        local normal,muted=wx.wxColour("#164D67"),wx.wxColour("#636B72");
        function browser.mark(name)
            event=name;
            local used={};
            if (browser.current) then
                for _,v in ipairs(rules.Cards) do
                    if (v.Set==current.Set and v.Card==current.Card) then used[v.Event]=true; end
                end
                for _,map in ipairs(maps) do
                    local override=detail.Overrides[Rules.mapID(map)];
                    local key=override and override.Event or Rules.mapped(map,current.row).Event;
                    if (key~="") then used[key]=true; end
                end
            end
            for key,o in pairs(tabs) do
                local caption=key..(used[key] and " *" or "");
                if (o:GetLabel()~=caption) then o:SetLabel(caption); end
                o:SetForegroundColour((used[key] or key==name) and normal or muted);
                if (o:GetValue()~=(key==name)) then o:SetValue(key==name); end
            end
        end
        for _,def in ipairs(rules.Events) do
            local name=def.Name;
            local w,h=d:GetTextExtent(name.." *");
            local o=wx.wxToggleButton(d,wx.wxID_ANY,name,wx.wxDefaultPosition,
                wx.wxSize(w+12,math.max(21,h+5)),wx.wxBU_EXACTFIT);
            o:SetToolTip(def.Description~="" and def.Description or name);
            bar:Add(o,0,wx.wxALL,0);
            tabs[name]=o;
            o:Connect(wx.wxEVT_COMMAND_TOGGLEBUTTON_CLICKED,function() selectEvent(name); end);
        end
        local function values()
            local map=maps[mapping:GetSelection()+1];
            if (not map) then return; end
            local base=Rules.mapped(map,current.row);
            local override=detail.Overrides[Rules.mapID(map)] or {};
            for key,field in pairs(fields) do
                local v=override[key];
                field.label:SetLabel(key..(v and " (override)" or " (column)"));
                field.input:SetForegroundColour(wx.wxColour(v and "#8B4816" or "#23618A"));
                field.input:SetToolTip("Studio value: "..base[key]);
                if (field.input:GetValue()~=(v or base[key])) then field.input:ChangeValue(v or base[key]); end
            end
        end
        for _,key in ipairs({"Event","Ability","Args"}) do
            local label=wx.wxStaticText(pane,wx.wxID_ANY,key);
            local input=wx.wxTextCtrl(pane,wx.wxID_ANY,"",wx.wxDefaultPosition,wx.wxSize(166,-1));
            mapped:Add(label,0,wx.wxTOP,4);
            mapped:Add(input,0,wx.wxEXPAND);
            fields[key]={input=input,label=label};
            input:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED,function()
                if (loading or not detail) then return; end
                local map=maps[mapping:GetSelection()+1];
                if (not map) then return; end
                local id=Rules.mapID(map);
                local override=detail.Overrides[id] or {};
                local v=input:GetValue();
                override[key]=v~=Rules.mapped(map,current.row)[key] and v or nil;
                detail.Overrides[id]=next(override) and override or nil;
                values(); change();
            end);
        end
        local restore=wx.wxButton(pane,wx.wxID_ANY,"Restore columns");
        mapped:Add(restore,0,wx.wxTOP,4);
        restore:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function()
            local map=maps[mapping:GetSelection()+1];
            if (map and detail) then detail.Overrides[Rules.mapID(map)]=nil; values(); change(); end
        end);
        mapping:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,values);
        local stacking=wx.wxBoxSizer(wx.wxVERTICAL);
        body:Add(stacking,0,wx.wxEXPAND);
        stacking:Add(wx.wxStaticText(pane,wx.wxID_ANY,"Stacking"),0,wx.wxTOP,8);
        local widgets,filters=appearance(pane,{},"Card",layout.decks,stacking);
        for key,o in pairs(widgets) do
            local function modify()
                if (loading or not detail) then return; end
                local v;
                if (key=="Spacing") then
                    if (o:GetValue()>=0) then v=o:GetValue(); end
                elseif (o:GetSelection()>0) then
                    v=Rules.options[key] and o:GetStringSelection() or filters[o:GetSelection()];
                end
                if (detail.Style[key]~=v) then detail.Style[key]=v; change(); end
            end
            o:Connect(key=="Spacing" and wx.wxEVT_COMMAND_SPINCTRL_UPDATED or wx.wxEVT_COMMAND_CHOICE_SELECTED,modify);
            if (key=="Spacing") then o:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED,modify); end
        end
        local function selectCard()
            loading=true;
            current=rows[list:GetSelection()+1];
            browser.current=current and current.unique and current or nil;
            detail=browser.current and Rules.detail(rules,current.Set,current.Card,true) or nil;
            maps={};
            mapping:Clear();
            local lines={};
            if (current) then
                for _,k in ipairs(current.set.headers) do lines[#lines+1]=k.."   "..tostring(current.row[k] or ""); end
                if (not detail) then table.insert(lines,1,"A unique card name is required to edit."); end
            end
            columns=table.concat(lines,"\n");
            if (detail) then
                for _,map in ipairs(rules.Mappings) do
                    if (map.Set==current.Set) then
                        maps[#maps+1]=map;
                        mapping:Append(map.Event.." / "..map.Ability.." / "..map.Args);
                    end
                end
                if (#maps>0) then mapping:SetSelection(0); values(); end
                for k,o in pairs(widgets) do
                    local value=detail.Style[k];
                    if (k=="Spacing") then o:SetValue(value or -1);
                    else o:SetSelection(0); if (value) then o:SetStringSelection(value); end end
                end
            end
            mapped:ShowItems(#maps>0);
            stacking:ShowItems(detail~=nil);
            pane:Scroll(0,0);
            request();
            loading=false;
            selectEvent(event);
        end
        local function filter()
            local all=true;
            for i in ipairs(sorted) do if (sets:IsChecked(i-1)) then all=false; end end
            local query=search:GetValue():lower();
            rows={}; list:Clear();
            local selected=0;
            for i,set in ipairs(sorted) do
                if (all or sets:IsChecked(i-1)) then
                    local counts,items={},{};
                    for j,row in ipairs(set.rows) do
                        local name=row[set.key] or "";
                        counts[name]=(counts[name] or 0)+1;
                        local label=set.name:trim().." "..name:trim();
                        if (label:lower():find(query,1,true)) then
                            items[#items+1]={Set=set.id,Card=name,row=row,set=set,label=label,index=j};
                        end
                    end
                    table.sort(items,function(a,b)
                        local x,y=a.Card:lower(),b.Card:lower();
                        if (x==y) then return a.index<b.index; end
                        return x<y;
                    end);
                    for _,v in ipairs(items) do
                        v.unique=counts[v.Card]==1 and v.Card:find("%S")~=nil;
                        if (current and current.row==v.row) then selected=#rows; end
                        rows[#rows+1]=v;
                        list:Append(v.label);
                    end
                end
            end
            if (#rows>0) then list:SetSelection(selected); end
            selectCard();
        end
        sets:Connect(wx.wxEVT_COMMAND_CHECKLISTBOX_TOGGLED,filter);
        search:Connect(wx.wxEVT_COMMAND_TEXT_UPDATED,filter);
        list:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,selectCard);
        face:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,request);
        canvas:Connect(wx.wxEVT_PAINT,function()
            local dc=wx.wxPaintDC(canvas);
            dc:Clear();
            if (current) then
                local size=canvas:GetClientSize();
                local ok,message=preview.paint(dc,nil,4,4,math.max(1,size:GetWidth()-8),math.max(1,size:GetHeight()-8),face:GetSelection()==1);
                if (not ok) then dc:DrawText(message or "No preview",8,8); end
            end
            dc:delete();
        end);
        filter();
        browser.mark(event);
    end
    return require("Windows.Architect.Rules").show(parent,layout,browser);
end

return Editor;
