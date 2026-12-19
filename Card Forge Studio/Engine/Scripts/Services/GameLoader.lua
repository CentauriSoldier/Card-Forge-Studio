--[[!
@fqxn CardForgeEngine.Services.GameLoader
@desc Decode the saved Architect project without executing its contents. The session
    builder takes data so another content source can use the same runtime later.
!]]
local Storage = require("Architect.Storage");
local GameLoader = {};
local _tKinds = {Table=true,Player=true,Game=true,OutOfGame=true,Zone=true,DMZ=true,
    Deck=true,PlayArea=true,Discard=true,Hand=true,Fan=true,DicePool=true,D4=true,D6=true,D8=true,
    D10=true,D12=true,D16=true,D20=true,D24=true,D100=true};

local function area(tRows,nSeat,sName,bFirst,loadDeck)
    local tObjects = {};
    local sRoot = nSeat == 0 and "Table" or "Player";
    assert(tRows and tRows[1] and tRows[1].Kind == sRoot, "Missing "..sRoot.." root in "..sName);
    for i,t in ipairs(tRows) do
        local sWhere = sName.." / placement "..i;
        assert(_tKinds[t.Kind] and type(t.Name) == "string" and t.Name:find("%S"), "Invalid object in "..sWhere);
        assert(t.Width and t.Height and t.X and t.Y and t.Width > 0 and t.Height > 0 and
            math.max(t.X,t.Y,t.Width,t.Height) <= 1000000, "Invalid dimensions in "..sWhere);
        local o = CardForgeEngine.Placement(t,nSeat,i);
        if (i == 1) then
            assert(not t.Parent, "Root cannot have a parent in "..sWhere);
        else
            local oParent = assert(tObjects[t.Parent], "Invalid parent in "..sWhere);
            local r = oParent.getBounds();
            assert(t.X+t.Width <= r[3] and t.Y+t.Height <= r[4], "Outside parent in "..sWhere);
            local tSettings = t.Settings and t.Settings[1];
            local tAccess = tSettings and tSettings.Access and tSettings.Access[1];
            if (bFirst or not tAccess or tAccess.Scope ~= "Game") then
                if (t.Kind=="Deck" or t.Kind=="Discard" or t.Kind=="PlayArea") then loadDeck(o,tSettings); end
                oParent.addChild(o);
            end
        end
        tObjects[i] = o;
    end
    -- Resolve exclusions in root coordinates, including nested placements.
    local spots,blocked,exclusions = {},{},{};
    local function collect(root,x,y)
        for _,child in ipairs(root.getChildZones()) do
            local r = child.getBounds();
            local left,top = x+r[1],y+r[2];
            local kind = child.getKind();
            if (kind=="DMZ" or kind=="Discard" or kind=="PlayArea") then
                local list = kind=="DMZ" and exclusions or spots;
                list[child] = {left,top,left+r[3],top+r[4]};
            end
            collect(child,left,top);
        end
    end
    collect(tObjects[1],0,0);
    for spot,a in pairs(spots) do
        for _,b in pairs(exclusions) do
            if (a[1]<b[3] and a[3]>b[1] and a[2]<b[4] and a[4]>b[2]) then blocked[spot]=true; break; end
        end
    end
    return {name=sName, root=tObjects[1],spots=spots,blocked=blocked};
end

function GameLoader.build(tData,tCounts,nViewer,sTitle,bDevelopment,pGame,tCatalog)
    local loadDeck = require("Scripts.Services.DeckLoader").create(tData.Decks or {},pGame,tCatalog,tData.Grid and tData.Grid[1] and tData.Grid[1].Rules);
    assert(tData.Profiles and #tCounts == #tData.Profiles, "Profile count changed. Reopen test setup.");
    local tSeats = {};
    for i,t in ipairs(tData.Profiles) do
        local n = tCounts[i];
        assert(type(n) == "number" and n%1 == 0 and n >= t.Minimum and n <= t.Maximum and #tSeats+n <= 99,
            "Invalid player count for "..t.Name);
        for j = 1,n do
            tSeats[#tSeats+1] = area(t.Objects,#tSeats+1,t.Name,j == 1,loadDeck);
        end
    end
    return CardForgeEngine.Session(tSeats,area(tData.Table,0,"Shared Table",true,loadDeck),nViewer,sTitle,bDevelopment);
end

function GameLoader.open(pFile,sCounts,sViewer,sTitle)
    assert(type(pFile) == "string" and pFile ~= "", "Missing Architect file.");
    assert(type(sCounts) == "string" and sCounts:match("^%d[%d,]*$") and
        not sCounts:find(",,") and not sCounts:find(",$"), "Invalid profile counts.");
    assert(type(sViewer) == "string" and sViewer:match("^%d+$"), "Invalid viewing seat.");
    local tCounts = {};
    for s in sCounts:gmatch("%d+") do tCounts[#tCounts+1] = tonumber(s); end
    local h = assert(io.open(pFile,"rb"));
    local sBytes,sError = h:read("a");
    h:close();
    return GameLoader.build(Storage.decode(assert(sBytes,sError)),tCounts,tonumber(sViewer),sTitle or "Local game",true,
        pFile:match("^(.*)[/\\]") or ".");
end

return GameLoader;
