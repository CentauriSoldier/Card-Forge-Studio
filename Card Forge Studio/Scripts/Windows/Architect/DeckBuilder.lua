--[[!
@fqxn CFS.Windows.Architect.DeckBuilder
@desc Edits one named recipe using saved cards from the active game. Preview draws never replace the recipe.
!]]
local wx = require("wx");
local Decks = require("Architect.Decks");
local Builder = {};

--[[!
@fqxn CFS.Windows.Architect.DeckBuilder.create
@desc Creates a modal draft. OK commits the definition to the working layout only.
!]]
function Builder.create(dParent, tLayout, nIndex, tCatalog, oNew)
    local tSource = tLayout.decks[nIndex];
    local tDraft = tSource and tSource.draft() or {name="",kind="Deck",rules={}};
    local d = wx.wxDialog(dParent,wx.wxID_ANY,"Deck Builder",wx.wxDefaultPosition,wx.wxDefaultSize,
        wx.wxDEFAULT_DIALOG_STYLE+wx.wxRESIZE_BORDER);
    local body = wx.wxBoxSizer(wx.wxVERTICAL);
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.row
    @desc Adds a horizontal control group to the dialog.
    !]]
    local function row(nWeight)
        local o = wx.wxBoxSizer(wx.wxHORIZONTAL);
        body:Add(o,nWeight or 0,wx.wxEXPAND+wx.wxLEFT+wx.wxRIGHT+wx.wxTOP,10);
        return o;
    end
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.put
    @desc Places one control with standard spacing.
    !]]
    local function put(o,w,n)
        o:Add(w,n or 0,wx.wxRIGHT+(n and wx.wxEXPAND or wx.wxALIGN_CENTER_VERTICAL),6);
        return w;
    end
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.choice
    @desc Creates a single-selection list.
    !]]
    local function choice(o,t)
        return put(o,wx.wxChoice(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(160,-1),t),1);
    end
    local pIcons = assert(debug.getinfo(1,"S").source:match("^@(.+[/\\])")).."../../../Images/Controls/";
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.action
    @desc Adds an accessible action using the PNG companion of the control SVG.
    !]]
    local function action(oRow,sIcon,sHint)
        local oBitmap = wx.wxBitmap(pIcons..sIcon..".png",wx.wxBITMAP_TYPE_PNG);
        local oButton = wx.wxBitmapButton(d,wx.wxID_ANY,oBitmap,wx.wxDefaultPosition,wx.wxSize(30,30));
        oButton:SetName(sHint);
        oButton:SetToolTip(sHint);
        return put(oRow,oButton);
    end
    local top = row();
    put(top,wx.wxStaticText(d,wx.wxID_ANY,"Name"));
    local name = put(top,wx.wxTextCtrl(d,wx.wxID_ANY,tDraft.name),2);
    local kind = choice(top,Decks.types);
    kind:SetStringSelection(tDraft.kind);
    local formats = Decks.profiles();
    local profileRow = row();
    put(profileRow,wx.wxStaticText(d,wx.wxID_ANY,"Print profile"));
    local profile = choice(profileRow,{});
    profile:SetToolTip("Cut outline only. The largest card by area sets the footprint at 300 DPI.");
    for i,t in ipairs(formats) do
        profile:Append(t.label);
        if (t.id == (tDraft.profile or "")) then profile:SetSelection(i-1); end
    end
    local labels = row();
    put(labels,wx.wxStaticText(d,wx.wxID_ANY,"Saved card set"),1);
    put(labels,wx.wxStaticText(d,wx.wxID_ANY,"Filter column"),1);
    put(labels,wx.wxStaticText(d,wx.wxID_ANY,"Matching value"),1);
    local filters = row();
    local sets,column,value = choice(filters,{}),choice(filters,{}),choice(filters,{});
    for _, t in ipairs(tCatalog) do sets:Append(t.name); end
    sets:SetSelection(0);
    local heads = row();
    put(heads,wx.wxStaticText(d,wx.wxID_ANY,"Available cards"),1);
    local total = put(heads,wx.wxStaticText(d,wx.wxID_ANY,"Recipe"),1);
    local lists = row(1);
    local cards = put(lists,wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(310,250),{},wx.wxLB_HSCROLL),1);
    local rules = put(lists,wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(310,250),{},wx.wxLB_HSCROLL),1);
    local tools = row();
    put(tools,wx.wxStaticText(d,wx.wxID_ANY,"Quantity"));
    local qty = put(tools,wx.wxSpinCtrl(d,wx.wxID_ANY,"1",wx.wxDefaultPosition,wx.wxSize(68,-1),wx.wxSP_ARROW_KEYS,1,999,1));
    local fixed = action(tools,"Architect/AddCard","Add Card");
    local random = action(tools,"Architect/AddRandom","Add Random");
    local repeats = put(tools,wx.wxCheckBox(d,wx.wxID_ANY,"Allow repeats"));
    repeats:SetToolTip("Applies within each random line. Separate lines draw independently.");
    tools:AddStretchSpacer();
    local remove = action(tools,"Delete","Remove");
    local foot = row();
    local preview = action(foot,"Architect/PreviewDraw","Preview Draw");
    foot:AddStretchSpacer();
    local apply = put(foot,wx.wxButton(d,wx.wxID_ANY,"Apply"));
    put(foot,wx.wxButton(d,wx.wxID_CANCEL,"Cancel"));
    body:AddSpacer(10);
    d:SetSizerAndFit(body);
    d:SetMinSize(d:GetSize());
    local tSet, tPool, tValues, sColumn, sValue;

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.refresh
    @desc Rebuilds the recipe display and its physical count.
    !]]
    local function refresh()
        local n = 0;
        rules:Clear();
        for _, t in ipairs(tDraft.rules) do
            n = n+t.count;
            rules:Append(t.count.." x "..t.label);
        end
        total:SetLabel("Recipe ("..n.." cards)");
        if (#tDraft.rules > 0) then rules:SetSelection(#tDraft.rules-1); end
        remove:Enable(n>0);
        preview:Enable(n>0);
        apply:Enable(n>0);
    end
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.filter
    @desc Shows only eligible saved rows in the selected pool.
    !]]
    local function filter()
        sValue = tValues[value:GetSelection()+1] or "";
        tPool = Decks.pool(tSet,sColumn,sValue);
        cards:Clear();
        for _, t in ipairs(tPool) do cards:Append(t[tSet.key]); end
        if (#tPool > 0) then cards:SetSelection(0); end
        fixed:Enable(#tPool>0);
        random:Enable(#tPool>0);
    end
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.values
    @desc Lists distinct values of the selected column.
    !]]
    local function values()
        sColumn = tSet.headers[column:GetSelection()] or "";
        value:Clear();
        tValues = {};
        local tSeen = {};
        if (sColumn ~= "") then
            for _, t in ipairs(tSet.rows) do
                local s = t[sColumn];
                if (s and not tSeen[s]) then tValues[#tValues+1] = s; tSeen[s] = true; end
            end
            table.sort(tValues);
            for _, s in ipairs(tValues) do value:Append(s == "" and "(blank)" or s); end
        else
            value:Append("All values");
        end
        value:Enable(sColumn ~= "");
        if (value:GetCount()>0) then value:SetSelection(0); end
        filter();
    end
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.selectSet
    @desc Switches only the builder's snapshot.
    !]]
    local function selectSet()
        tSet = tCatalog[sets:GetSelection()+1];
        column:Clear();
        column:Append("All cards");
        for _, s in ipairs(tSet.headers) do column:Append(s); end
        column:SetSelection(0);
        values();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.add
    @desc Appends a fixed selection or a random draw from the current filter.
    !]]
    local function add(oEvent)
        local w,_,sReason = Decks.size(tDraft,tSet.id);
        if (not w) then wx.wxMessageBox(sReason,"Cannot add cards",wx.wxOK,d); return; end
        local bCard = oEvent:GetId() == fixed:GetId();
        local sMode = bCard and "Card" or repeats:GetValue() and "Repeat" or "Random";
        local s = sValue;
        local label = tSet.name.." / ";
        if (bCard) then
            local tRow = tPool[cards:GetSelection()+1];
            if (not tRow) then return; end
            s = tRow[tSet.key];
            label = label..s;
        else
            label = label.."Random "..(sColumn == "" and "(all)" or sColumn.." = "..s)
                ..(sMode == "Repeat" and " (repeats allowed)" or "");
        end
        tDraft.rules[#tDraft.rules+1] = {id=tSet.id,mode=sMode,column=bCard and "" or sColumn,
            value=s,count=qty:GetValue(),label=label};
        refresh();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.remove
    @desc Removes only the selected draft line.
    !]]
    local function removeLine()
        local i = rules:GetSelection()+1;
        if (i > 0) then table.remove(tDraft.rules,i); refresh(); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.resolve
    @desc Validates a draft and either displays the resulting cards or applies the recipe.
    !]]
    local function resolve(oEvent)
        local bApply = oEvent:GetId() == apply:GetId();
        tDraft.name = name:GetValue():match("^%s*(.-)%s*$");
        tDraft.kind = kind:GetStringSelection();
        if (bApply) then
            local bValid = tDraft.name ~= "";
            for i, t in ipairs(tLayout.decks) do
                if (i ~= nIndex and t.name:lower() == tDraft.name:lower()) then bValid = false; end
            end
            if (not bValid) then
                wx.wxMessageBox("Enter a unique name.","Deck Builder",wx.wxOK,d);
                name:SetFocus();
                return;
            end
        end
        local w,_,sReason = Decks.size(tDraft);
        if (not w) then wx.wxMessageBox(sReason,"Cannot build",wx.wxOK,d); return; end
        local bOK, oDeck, tSources = pcall(Decks.build,tDraft,tCatalog);
        if (not bOK) then
            wx.wxMessageBox(tostring(oDeck),"Cannot build",wx.wxOK+wx.wxICON_WARNING,d);
            return;
        end
        if (bApply) then
            local format = formats[profile:GetSelection()+1];
            if (not format) then wx.wxMessageBox("Select a print profile.","Deck Builder",wx.wxOK,d); return; end
            tDraft.profile = format.id;
            local oRecipe = CFS.Architect.DeckRecipe(tDraft);
            local ok,s = tLayout.fitRecipe(nIndex,oRecipe,oNew);
            if (not ok) then wx.wxMessageBox(s,"Cannot fit deck",wx.wxOK,d); return; end
            nIndex = nIndex or #tLayout.decks+1;
            tLayout.decks[nIndex] = oRecipe;
            if (d:IsModal()) then d:EndModal(wx.wxID_OK); end
        else
            local tNames = {};
            for i, oCard in ipairs(oDeck.getCards()) do
                local t = tSources[oCard];
                local set = tCatalog[t.set];
                tNames[i] = i..". "..set.name.." / "..t.row[set.key];
            end
            local o = wx.wxSingleChoiceDialog(d,#tNames.." cards","Preview Draw",tNames);
            o:ShowModal();
            o:Destroy();
        end
    end
    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.quantity
    @desc Double-click a line to change its count in place without altering its filter or ordering.
    !]]
    local function quantity()
        local i = rules:GetSelection()+1;
        local t = tDraft.rules[i];
        if (not t) then return; end
        local n = wx.wxGetNumberFromUser(t.label,"Quantity","Edit Quantity",t.count,1,999,d);
        if (n > 0) then
            t.count = math.floor(n);
            refresh();
            rules:SetSelection(i-1);
        end
    end
    rules:SetToolTip("Double-click a recipe line to edit its quantity.");
    rules:Connect(wx.wxEVT_COMMAND_LISTBOX_DOUBLECLICKED,quantity);
    sets:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,selectSet);
    column:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,values);
    value:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,filter);
    fixed:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,add);
    random:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,add);
    remove:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,removeLine);
    preview:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,resolve);
    apply:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,resolve);
    selectSet();
    refresh();
    return {dialog=d,profile=profile,name=name,kind=kind,sets=sets,column=column,value=value,cards=cards,rules=rules,
        fixed=fixed,random=random,repeats=repeats,qty=qty,remove=remove,preview=preview,apply=apply};
end

--[[!
@fqxn CFS.Windows.Architect.DeckBuilder.show
@desc Opens the game catalog and returns the applied recipe index, or nil on cancellation.
!]]
function Builder.show(dParent,tLayout,nIndex,oNew)
    local bOK, tCatalog = pcall(Decks.catalog);
    if (not bOK or #tCatalog == 0) then
        wx.wxMessageBox(bOK and "Save a card set first." or tostring(tCatalog),"Deck Builder",wx.wxOK,dParent);
        return;
    end
    local t = Builder.create(dParent,tLayout,nIndex,tCatalog,oNew);
    t.dialog:CentreOnParent();
    local bApplied = t.dialog:ShowModal() == wx.wxID_OK;
    t.dialog:Destroy();
    if (bApplied) then return nIndex or #tLayout.decks; end
end

return Builder;
