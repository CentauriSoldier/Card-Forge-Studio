--[[!
@fqxn CardForgeEngine.Services.DeckLoader
@desc Resolve only the saved sets referenced by live decks. Share source rows
    within a session while building independent CoG instances per placement.
!]]
local Decks = require("Architect.Decks");
local CSV = require("FTCSV.ftcsv");
local DeckLoader = {};
local INI = require("Plugins.INI");

local function artwork(pInfo)
    local wx = require("wx");
    local file = wx.wxFileName(pInfo);
    file:Normalize(wx.wxPATH_NORM_DOTS+wx.wxPATH_NORM_ABSOLUTE);
    pInfo = file:GetFullPath();
    file:delete();
    local color = INI.GetValue(pInfo,"SETTINGS","ForgeCanvasColor");
    if (not color:match("^#%x%x%x%x%x%x$")) then
        local root = os.getenv("LOCALAPPDATA");
        local cfg = root and root.."/Card Forge Studio/Card Forge Studio.cfg";
        if (cfg and wx.wxFileExists(cfg)) then
            color = INI.GetValue(cfg,"Settings","ForgeCanvasColor");
        end
    end
    local back = tonumber((INI.GetValue(pInfo,"Export.PNG","BackRow")));
    return {
        canvas=color:match("^#%x%x%x%x%x%x$") or "#FFFFFF",
        profile=INI.GetValue(pInfo,"SETTINGS","PrintOverlayProfile"),
        individual=INI.GetValue(pInfo,"Export.PNG","Backs")=="individual",
        backRow=back and back>0 and back%1==0 and back or 1,
    };
end

local function readSet(pGame,sID)
    assert(pGame and string.isuuid(sID),"Invalid saved card set.");
    local h = assert(io.open(pGame.."/CardSets/"..sID.."/Data.csv","rb"));
    local s,err = h:read("a");
    h:close();
    assert(s,err);
    local rows,headers = CSV.parse(s,",",{loadFromString=true});
    if (#headers==1) then
        -- Match Studio's single-column handling of a final record separator.
        rows,headers = CSV.parse(s:gsub("\r?\n$",""),",",{loadFromString=true});
    end
    local key = headers[1];
    for _,v in ipairs(headers) do
        if (v:upper()=="NAME") then key=v; break; end
    end
    return {id=sID,name=sID,rows=rows,headers=headers,key=key,
        artwork=artwork(pGame.."/CardSets/"..sID.."/Info.ini")};
end

function DeckLoader.create(recipes,pGame,catalog,saved)
    local styles,filters = {},{};
    local function acceptance(recipe)
        if (not filters[recipe.name]) then
            if (not lxc.class.getbyname("CFS.Architect.AcceptanceRecipe")) then
                local path = assert(package.searchpath("Architect.AcceptanceRecipe",(package.path:gsub("%.lua",".lxc"))));
                lxc.loadFiles({path},_G);
            end
            filters[recipe.name]=CFS.Architect.AcceptanceRecipe(recipe);
        end
        return filters[recipe.name];
    end
    for _,detail in ipairs(saved and saved[1].Details or {}) do
        styles[detail.Set] = styles[detail.Set] or {};
        styles[detail.Set][detail.Card] = detail.Style[1];
    end
    local sets,indices = catalog or {},{};
    return function(o,settings)
        local index = settings and settings.Recipe or 0;
        if (o.getKind()=="Discard" or o.getKind()=="PlayArea") then
            assert(index==0,"Discard piles must start empty.");
            local filter;
            local id = settings and settings.Acceptance or 0;
            if (id~=0) then
                local recipe = assert(recipes[id],"Missing discard filter for "..o.getName());
                filter = acceptance(recipe);
            end
            local purpose = settings and settings.Purpose or "Discard";
            assert(purpose=="Play" or purpose=="Reserved" or purpose=="Discard","Invalid card spot purpose.");
            if (o.getKind()=="PlayArea") then
                for _,recipe in ipairs(recipes) do
                    if (recipe.kind=="Acceptance") then acceptance(recipe); end
                end
                o.setArea(filter,filters);
            else o.setDiscard(CoG.BaseDeck(),filter,purpose); end
            return;
        end
        if (index==0) then return; end
        assert(o.getKind()=="Deck","Only a deck can have starting cards.");
        local recipe = assert(recipes[index],"Missing recipe for "..o.getName());
        assert(settings.Facing=="Up" or settings.Facing=="Down","Invalid deck facing.");
        for _,rule in ipairs(recipe.rules) do
            local id = rule.id;
            assert(type(id)=="string" and string.isuuid(id),"Invalid card set ID.");
            if (not sets[id]) then sets[id] = readSet(pGame,id); end
            if (not indices[id]) then
                local lookup = {};
                for i,row in ipairs(sets[id].rows) do lookup[row]=i; end
                indices[id] = lookup;
            end
        end
        local deck,sources = Decks.build(recipe,sets);
        local cards = {};
        local finish,strength = o.getCardFinish();
        for _,card in deck.eachCard() do
            card.setFaceUp(settings.Facing=="Up");
            local source = sources[card];
            local row = assert(indices[source.set][source.row]);
            local style = sets[source.set].artwork;
            local back = style and not style.individual and style.backRow or row;
            local keys = {front=source.set.."/"..row.."/front",back=source.set.."/"..back.."/back"};
            local stack = styles[source.set] and styles[source.set][source.row[sets[source.set].key]];
            cards[card] = {stack=stack,width=o.getBounds()[3],depth=o.getBounds()[4],game=pGame,source=source,set=source.set,row=row,instance=card,finish=finish,strength=strength,keys=keys,backRow=back,style=style,
                mesh=CardForgeEngine.CardMesh(card,{Width=o.getBounds()[3],Depth=o.getBounds()[4],
                    Thickness=.30*64/25.4,FrontTexture=keys.front,BackTexture=keys.back})};
        end
        o.setDeck(deck,cards);
    end
end

-- Measure complete stacks before committing a move. Pack centered lines in
-- local coordinates, swapping axes for columns. Never shrink printed cards.
function DeckLoader.arrange(groups,width,depth,columns)
    local lines,run,total={},nil,0;
    local limit,cross=width,depth;
    if (columns) then limit,cross=depth,width; end
    for _,group in ipairs(groups) do
        local l,r,t,b=math.huge,-math.huge,math.huge,-math.huge;
        for _,slot in ipairs(group) do
            local card=slot.card;
            local angle=(card.rotation or 0)*math.pi/4;
            local c,s=math.abs(math.cos(angle)),math.abs(math.sin(angle));
            local w,h=(c*card.width+s*card.depth)/2,(c*card.depth+s*card.width)/2;
            l,r=math.min(l,slot.x-w),math.max(r,slot.x+w);
            t,b=math.min(t,slot.z-h),math.max(b,slot.z+h);
        end
        local a,h=r-l,b-t;
        if (columns) then a,h=h,a; end
        if (a>limit+.0001) then return nil; end
        if (not run or run.length+a>limit+.0001) then
            run={length=0,span=0};
            lines[#lines+1]=run;
        end
        run[#run+1]={group=group,left=l,top=t,length=a,span=h};
        run.length=run.length+a;
        total=total+math.max(0,h-run.span);
        run.span=math.max(run.span,h);
    end
    if (total>cross+.0001) then return nil; end
    local output={};
    local gap=math.min(10,(cross-total)/math.max(1,#lines-1));
    local y=-(total+gap*(#lines-1))/2;
    for _,line in ipairs(lines) do
        local step=math.min(10,(limit-line.length)/math.max(1,#line-1));
        local x=-(line.length+step*(#line-1))/2;
        for _,box in ipairs(line) do
            local left,top=x,y+(line.span-box.span)/2;
            if (columns) then left,top=top,left; end
            for i,v in ipairs(box.group) do
                output[#output+1]={card=v.card,x=left+v.x-box.left,z=top+v.z-box.top,level=i-1};
            end
            x=x+box.length+step;
        end
        y=y+line.span+gap;
    end
    return output;
end

return DeckLoader;
