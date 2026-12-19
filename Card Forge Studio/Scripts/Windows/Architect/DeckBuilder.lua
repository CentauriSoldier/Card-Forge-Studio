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
function Builder.create(dParent, tLayout, nIndex, tCatalog, oNew, bAcceptance)
    local tSource = tLayout.decks[nIndex];
    bAcceptance = bAcceptance or (tSource and tSource.kind == "Acceptance");
    local tDraft = tSource and tSource.draft() or {name="",kind=bAcceptance and "Acceptance" or "Deck",rules={}};
    local d = wx.wxDialog(dParent,wx.wxID_ANY,bAcceptance and "Card Filter" or "Deck Builder",wx.wxDefaultPosition,wx.wxDefaultSize,
        wx.wxDEFAULT_DIALOG_STYLE+wx.wxRESIZE_BORDER);
    local layout = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local viewer = wx.wxPanel(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(330,460));
    layout:Add(viewer,1,wx.wxEXPAND+wx.wxLEFT+wx.wxTOP+wx.wxBOTTOM,10);
    local body = wx.wxBoxSizer(wx.wxVERTICAL);
    layout:Add(body,2,wx.wxEXPAND);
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
    local kind = choice(top,bAcceptance and {"Card Filter"} or Decks.types);
    kind:SetStringSelection(bAcceptance and "Card Filter" or tDraft.kind);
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
    local filterRow = row();
    local sHint = "Include every card matching the saved filter once. The count updates each time the deck is built.";
    local addFilter = action(filterRow,"Architect/AddFilter","Add Filter");
    addFilter:SetToolTip(bAcceptance and "Accept all current and future matches without selecting cards." or sHint);
    local filterLabel = put(filterRow,wx.wxStaticText(d,wx.wxID_ANY,"Add filter"));
    local lists = row(1);
    local source = wx.wxBoxSizer(wx.wxVERTICAL);
    local tools = wx.wxBoxSizer(wx.wxVERTICAL);
    local destination = wx.wxBoxSizer(wx.wxVERTICAL);
    lists:Add(source,1,wx.wxEXPAND);
    lists:Add(tools,0,wx.wxEXPAND+wx.wxLEFT+wx.wxRIGHT,14);
    lists:Add(destination,1,wx.wxEXPAND+wx.wxRIGHT,6);
    local available = wx.wxStaticText(d,wx.wxID_ANY,"Available cards");
    source:Add(available,0,wx.wxBOTTOM,6);
    local cards = wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(270,250),{},wx.wxLB_HSCROLL+wx.wxLB_EXTENDED);
    source:Add(cards,1,wx.wxEXPAND);
    tools:AddStretchSpacer();
    local selection = wx.wxBoxSizer(wx.wxHORIZONTAL);
    tools:Add(selection,0,wx.wxEXPAND);
    local fixed = action(selection,"Architect/AddCard","Add Selected");
    put(selection,wx.wxStaticText(d,wx.wxID_ANY,bAcceptance and "Accept by name" or "Add selected"));
    local copies = wx.wxBoxSizer(wx.wxHORIZONTAL);
    tools:Add(copies,0,wx.wxTOP,6);
    local quantityLabel = put(copies,wx.wxStaticText(d,wx.wxID_ANY,"Copies each"));
    local qty = put(copies,wx.wxSpinCtrl(d,wx.wxID_ANY,"1",wx.wxDefaultPosition,wx.wxSize(68,-1),wx.wxSP_ARROW_KEYS,1,999,1));
    local draw = wx.wxBoxSizer(wx.wxHORIZONTAL);
    if (not bAcceptance) then
        tools:Add(wx.wxStaticLine(d,wx.wxID_ANY),0,wx.wxEXPAND+wx.wxTOP+wx.wxBOTTOM,11);
    end
    tools:Add(draw,0,wx.wxEXPAND);
    local random = action(draw,"Architect/AddRandom","Add Random");
    random:SetToolTip("Draw this many cards from the current filter each time the deck is built.");
    put(draw,wx.wxStaticText(d,wx.wxID_ANY,"Add random"));
    local amount = wx.wxBoxSizer(wx.wxHORIZONTAL);
    tools:Add(amount,0,wx.wxTOP,6);
    put(amount,wx.wxStaticText(d,wx.wxID_ANY,"Cards"));
    local drawQty = put(amount,wx.wxSpinCtrl(d,wx.wxID_ANY,"1",wx.wxDefaultPosition,wx.wxSize(68,-1),wx.wxSP_ARROW_KEYS,1,999,1));
    local repeats = wx.wxCheckBox(d,wx.wxID_ANY,"Allow repeats");
    tools:Add(repeats,0,wx.wxTOP,6);
    repeats:SetToolTip("Applies within each random line. Separate lines draw independently.");
    tools:AddStretchSpacer();
    local total = wx.wxStaticText(d,wx.wxID_ANY,"Recipe");
    destination:Add(total,0,wx.wxBOTTOM,6);
    local rules = wx.wxListBox(d,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxSize(270,210),{},wx.wxLB_HSCROLL);
    destination:Add(rules,1,wx.wxEXPAND);
    local recipe = wx.wxBoxSizer(wx.wxHORIZONTAL);
    destination:Add(recipe,0,wx.wxEXPAND+wx.wxTOP,6);
    local remove = action(recipe,"Delete","Remove selected recipe line");
    put(recipe,wx.wxStaticText(d,wx.wxID_ANY,"Remove line"));
    recipe:AddStretchSpacer();
    local preview = action(recipe,"Architect/PreviewDraw","Preview Draw");
    local previewLabel = put(recipe,wx.wxStaticText(d,wx.wxID_ANY,"Preview draw"));
    local foot = row();
    foot:AddStretchSpacer();
    local apply = put(foot,wx.wxButton(d,wx.wxID_ANY,"Apply"));
    put(foot,wx.wxButton(d,wx.wxID_CANCEL,"Cancel"));
    body:AddSpacer(10);
    if (bAcceptance) then
        kind:Enable(false);
        profileRow:ShowItems(false);
        quantityLabel:Hide();
        qty:Hide();
        draw:ShowItems(false);
        amount:ShowItems(false);
        repeats:Hide();
        preview:Hide();
        previewLabel:Hide();
        recipe:Add(wx.wxStaticText(d,wx.wxID_ANY,"Any rule may match"),0,wx.wxALIGN_CENTER_VERTICAL);
    end
    d:SetSizerAndFit(layout);
    d:SetMinSize(d:GetSize());
    local size = d:GetSize();
    d:SetSize(wx.wxSize(math.max(size:GetWidth(),1140),math.max(size:GetHeight(),620)));
    local tSet, tPool, tValues, sColumn, sValue;

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.repaint
    @desc Invalidates the builder preview after a new selection or completed render.
    !]]
    local function repaint()
        viewer:Refresh(false);
    end
    local renderer = require("Windows.Architect.DeckPreview").create(nil,repaint);
    local nViewer = viewer:GetId();
    local nPreview;
    fixed:SetToolTip(bAcceptance and "Accept selected cards by name" or "Add Selected - Quantity applies to each selected card.");
    cards:SetToolTip("Ctrl-click to toggle cards. Shift-click to select a range. Ctrl+Shift-click to add a range.");

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.showCard
    @desc Requests the selected saved row without delaying cached selections.
    !]]
    local function showCard(oEvent)
        local nCount,tSelected = cards:GetSelections();
        local nRow = oEvent and oEvent:GetInt() or nPreview;
        if (not nRow or nRow < 0 or nRow >= #tPool or not cards:IsSelected(nRow)) then
            nRow = nPreview and nPreview < #tPool and cards:IsSelected(nPreview) and nPreview or tSelected[1];
        end
        nPreview = nRow;
        available:SetLabel("Available cards ("..nCount.." of "..#tPool.." selected)");
        fixed:Enable(nCount>0);
        renderer.selectRow(tSet,nRow and tPool[nRow+1]);
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.cardKey
    @desc Selects all visible rows without changing the saved filter or stealing shortcuts from other fields.
    !]]
    local function cardKey(oEvent)
        if (not CFS.Keybinds.Matches("Architect","SelectAll",oEvent)) then oEvent:Skip(); return; end
        cards:Freeze();
        for i=0,#tPool-1 do cards:SetSelection(i); end
        cards:Thaw();
        showCard();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.paintCard
    @desc Fits the card front to the left pane with its original proportions.
    !]]
    local function paintCard()
        local dc = wx.wxPaintDC(viewer);
        dc:SetBackground(wx.wxBrush(viewer:GetBackgroundColour()));
        dc:Clear();
        local size = viewer:GetClientSize();
        local ok,s = renderer.paint(dc,nil,0,0,size:GetWidth(),size:GetHeight());
        dc:SetTextForeground(viewer:GetForegroundColour());
        if (not ok) then dc:DrawText(s or (#tPool == 0 and "No matching cards" or "Select a card"),6,6); end
        dc:delete();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.closeViewer
    @desc Prevents callbacks into a destroyed builder while the current export finishes.
    !]]
    local function closeViewer(e)
        if (e:GetId() == nViewer) then renderer.close(); end
        e:Skip();
    end
    viewer:Connect(wx.wxEVT_PAINT,paintCard);
    viewer:Connect(wx.wxEVT_SIZE,repaint);
    viewer:Connect(wx.wxEVT_DESTROY,closeViewer);
    cards:Connect(wx.wxEVT_COMMAND_LISTBOX_SELECTED,showCard);
    cards:Connect(wx.wxEVT_KEY_DOWN,cardKey);

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.refresh
    @desc Rebuilds the recipe display and its physical count.
    !]]
    local function refresh()
        local n = 0;
        rules:Clear();
        if (bAcceptance) then
            for _,t in ipairs(tDraft.rules) do rules:Append(t.label); end
            n = #tDraft.rules;
            total:SetLabel("Accepted cards ("..n.." rules)");
            if (n > 0) then rules:SetSelection(n-1); end
            remove:Enable(n>0);
            apply:Enable(n>0);
            return;
        end
        for _, t in ipairs(tDraft.rules) do
            local count = Decks.quantity(t,tCatalog);
            n = n+(count or 0);
            local s = t.count == "All" and "All matching cards ("..(count or "?")..")" or t.count.." x";
            rules:Append(s.." "..t.label);
        end
        total:SetLabel("Recipe ("..n.." cards)");
        if (#tDraft.rules > 0) then rules:SetSelection(#tDraft.rules-1); end
        remove:Enable(#tDraft.rules>0);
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
        nPreview = nil;
        addFilter:Enable(#tPool>0);
        random:Enable(#tPool>0);
        filterLabel:SetLabel("Add filter  ("..#tPool.." matches)   "..(bAcceptance and
            "Accept all current and future matches" or "Include all current and future matches once, shuffled"));
        d:Layout();
        showCard();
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
        local pInfo = FS.CardSet.GetInfoINIPath(ProcSys.GetActiveGame().GetUUID(),tSet.id);
        local sColor = FS.CardSet.GetBackgroundColor(pInfo,"ForgeBackgroundColor");
        viewer:SetBackgroundColour(wx.wxColour(sColor));
        viewer:SetForegroundColour(wx.wxColour("#888888"));
        column:Clear();
        column:Append("All cards");
        for _, s in ipairs(tSet.headers) do column:Append(s); end
        column:SetSelection(0);
        values();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckBuilder.add
    @desc Adds selected names, the entire saved filter or a limited random draw.
    !]]
    local function add(oEvent)
        local bFilter = oEvent:GetId() == addFilter:GetId();
        if (bAcceptance) then
            local label = tSet.name.." / ";
            if (bFilter) then
                tDraft.rules[#tDraft.rules+1] = {id=tSet.id,key=tSet.key,mode="Match",column=sColumn,
                    value=sValue,label=label..(sColumn == "" and "All cards" or sColumn.." = "..sValue)};
            else
                local _,tSelected = cards:GetSelections();
                for _,nRow in ipairs(tSelected) do
                    local s = tPool[nRow+1][tSet.key];
                    tDraft.rules[#tDraft.rules+1] = {id=tSet.id,key=tSet.key,mode="Match",column=tSet.key,
                        value=s,label=label..tSet.key.." = "..s};
                end
            end
            refresh();
            return;
        end
        local w,_,sReason = Decks.size(tDraft,tSet.id);
        if (not w) then wx.wxMessageBox(sReason,"Cannot add cards",wx.wxOK,d); return; end
        local bCard = oEvent:GetId() == fixed:GetId();
        local label = tSet.name.." / ";
        if (bCard) then
            local _,tSelected = cards:GetSelections();
            for _,nRow in ipairs(tSelected) do
                local s = tPool[nRow+1][tSet.key];
                tDraft.rules[#tDraft.rules+1] = {id=tSet.id,mode="Card",column="",
                    value=s,count=qty:GetValue(),label=label..s};
            end
        else
            local sMode = not bFilter and repeats:GetValue() and "Repeat" or "Random";
            label = label.."Random "..(sColumn == "" and "(all)" or sColumn.." = "..sValue)
                ..(sMode == "Repeat" and " (repeats allowed)" or "");
            tDraft.rules[#tDraft.rules+1] = {id=tSet.id,mode=sMode,column=sColumn,
                value=sValue,count=bFilter and "All" or drawQty:GetValue(),label=label};
        end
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
        tDraft.kind = bAcceptance and "Acceptance" or kind:GetStringSelection();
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
        if (bAcceptance) then
            if (not bApply or #tDraft.rules == 0) then return; end
            nIndex = nIndex or #tLayout.decks+1;
            tLayout.setAcceptanceRecipe(nIndex,CFS.Architect.AcceptanceRecipe(tDraft));
            if (d:IsModal()) then d:EndModal(wx.wxID_OK); end
            return;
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
        local n;
        if (t.mode == "Random") then
            local edit = wx.wxDialog(d,wx.wxID_ANY,"Edit Quantity");
            local box = wx.wxBoxSizer(wx.wxVERTICAL);
            local check = wx.wxCheckBox(edit,wx.wxID_ANY,"All matching cards");
            check:SetToolTip(sHint);
            check:SetValue(t.count == "All");
            local initial = math.min(999,math.max(1,Decks.quantity(t,tCatalog) or 1));
            local spin = wx.wxSpinCtrl(edit,wx.wxID_ANY,tostring(initial),wx.wxDefaultPosition,
                wx.wxSize(80,-1),wx.wxSP_ARROW_KEYS,1,999,initial);
            --[[!
            @fqxn CFS.Windows.Architect.DeckBuilder.enableQuantity
            @desc Enables a fixed quantity when editing a limited random draw.
            !]]
            local function enableQuantity()
                spin:Enable(not check:GetValue());
            end
            check:Connect(wx.wxEVT_COMMAND_CHECKBOX_CLICKED,enableQuantity);
            enableQuantity();
            box:Add(check,0,wx.wxALL,10);
            box:Add(spin,0,wx.wxLEFT,10);
            box:Add(edit:CreateButtonSizer(wx.wxOK+wx.wxCANCEL),0,wx.wxALL,10);
            edit:SetSizerAndFit(box);
            if (edit:ShowModal() == wx.wxID_OK) then n = check:GetValue() and "All" or spin:GetValue(); end
            edit:Destroy();
        else
            n = wx.wxGetNumberFromUser(t.label,"Quantity","Edit Quantity",t.count,1,999,d);
        end
        if (n == "All" or (n and n > 0)) then
            t.count = n == "All" and n or math.floor(n);
            refresh();
            rules:SetSelection(i-1);
        end
    end
    if (not bAcceptance) then
        rules:SetToolTip("Double-click a recipe line to edit its quantity.");
        rules:Connect(wx.wxEVT_COMMAND_LISTBOX_DOUBLECLICKED,quantity);
    end
    sets:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,selectSet);
    column:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,values);
    value:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,filter);
    addFilter:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,add);
    fixed:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,add);
    random:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,add);
    remove:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,removeLine);
    preview:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,resolve);
    apply:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,resolve);
    selectSet();
    refresh();
    return {dialog=d,profile=profile,name=name,kind=kind,sets=sets,column=column,value=value,cards=cards,rules=rules,
        viewer=viewer,addFilter=addFilter,drawQty=drawQty,fixed=fixed,random=random,repeats=repeats,qty=qty,remove=remove,preview=preview,apply=apply};
end

--[[!
@fqxn CFS.Windows.Architect.DeckBuilder.show
@desc Opens the game catalog and returns the applied recipe index, or nil on cancellation.
!]]
function Builder.show(dParent,tLayout,nIndex,oNew,bAcceptance)
    local tCatalog = tLayout.session.catalog;
    if (#tCatalog == 0) then
        wx.wxMessageBox("Save a card set first.","Deck Builder",wx.wxOK,dParent);
        return;
    end
    local t = Builder.create(dParent,tLayout,nIndex,tCatalog,oNew,bAcceptance);
    t.dialog:CentreOnParent();
    local bApplied = t.dialog:ShowModal() == wx.wxID_OK;
    t.dialog:Destroy();
    if (bApplied) then return nIndex or #tLayout.decks; end
end

return Builder;
