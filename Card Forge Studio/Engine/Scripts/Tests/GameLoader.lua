--[[!
@fqxn CardForgeEngine.Tests.GameLoader
@desc Run with Studio Lua, the Engine directory and an optional saved Architect.lua.
    Build fixtures in memory. Never save changes to the supplied game.
!]]
local pRoot = assert(arg[1],"Supply the Engine directory.");
package.path = pRoot.."/?.lua;"..pRoot.."/?/init.lua;"..pRoot.."/../Scripts/Plugins/?.lua;"
    ..pRoot.."/../Scripts/Plugins/?/init.lua;"..pRoot.."/Scripts/Plugins/?.lua;"..pRoot.."/Scripts/Plugins/?/init.lua";
require("LuaEx.init");
require("CoG.load")();
package.path = package.path..";"..pRoot.."/../Scripts/?.lua";
local Loader = require("Scripts.Services.GameLoader");
local Storage = require("Architect.Storage");
local tRows = {
    {Kind="Player",Name="Player",X=0,Y=0,Width=800,Height=600},
    {Kind="Game",Name="Game",Parent=1,X=0,Y=0,Width=800,Height=600},
    {Kind="Hand",Name="Hand",Parent=2,X=100,Y=450,Width=500,Height=120},
};
local tData = {Version=1,Table={{Kind="Table",Name="Table",X=0,Y=0,Width=1000,Height=800}},
    Profiles={{Name="First",Minimum=1,Maximum=5,Objects=tRows},{Name="Second",Minimum=0,Maximum=1,Objects=tRows}}};
local function build(tCounts,nSeat)
    return Loader.build(Storage.decode(Storage.encode(tData)),tCounts,nSeat,"Test",true);
end
local oSolo = build({1,0},1);
assert(not oSolo.getArea(1).root.getChildZones()[1].getChildZones()[1].getDisplayText());
tRows[3].Settings = {{DisplayText="My hand"}};
assert(oSolo.isDevelopment() and oSolo.getSeatCount()==1 and not oSolo.plan(1).areas[0]);
tData.Table[2] = {Kind="Deck",Parent=1,Name="Draw",X=100,Y=200,Width=160,Height=224};
tData.Table[2].Settings = {{Surface={{Material="Wood",Color="#884422",Thickness=10,Elevation=2,Roughness=25}}}};
local oGlobal = build({2,1},0);
local oPile = oGlobal.plan(1).areas[0].source.root.getChildZones()[1];
assert(oPile.getMaterial().Color=="#884422" and oPile.getMaterial().Roughness==.25);
assert(oPile.getTransform().Y==2 and oPile.getTransform().Height==10);
local oSeat = build({2,1},2);
assert(oGlobal.getSeatCount()==3 and oGlobal.getViewer()==0 and oSeat.getViewer()==2);
assert(oGlobal.getArea(1).root ~= oGlobal.getArea(2).root);
assert(oGlobal.getArea(3).name=="Second");
local oHand = oGlobal.getArea(1).root.getChildZones()[1].getChildZones()[1];
assert(oHand.getDisplayText()=="My hand" and oHand.getName()=="Hand");
assert(oHand.getTransform().Z==510 and oHand.getTransform().Height==0);
assert(oHand.getMaterial().Emission==0);
assert(oGlobal.getArea(1).root.getChildZones()[1].getChildZones()[1].getKind()=="Hand");
assert(oGlobal.plan(2).areas[0].w == oSeat.plan(2).areas[0].w);
assert(oGlobal.plan(3).areas[3].angle==0 and not pcall(oSeat.plan,3));
assert(not pcall(build,{0,1},0) and not pcall(build,{6,1},0) and not pcall(build,{1,0},2));
assert(not pcall(build,{1},0) and not pcall(Storage.decode,"return os.exit()"));
local id = "01234567-1234-1234-1234-0123456789AB";
local catalog = {[id]={id=id,name="Test",key="Name",rows={{Name="Ace"}}}};
tData.Decks = {{name="Pack",kind="Deck",rules={{id=id,mode="Card",value="Ace",label="Ace",count=3}}}};
tRows[4] = {Kind="Deck",Parent=2,Name="Pile",X=0,Y=0,Width=160,Height=224,Settings={{Recipe=1,Facing="Up"}}};
local function decks()
    return Loader.build(Storage.decode(Storage.encode(tData)),{2,0},0,"Deck test",true,nil,catalog);
end
local game = decks();
local function pile(session,n)
    return session.getArea(n).root.getChildZones()[1].getChildZones()[2];
end
local a,b = pile(game,1),pile(game,2);
assert(a.getDeck().getCardCount()==3 and a.getDeck().peek()~=b.getDeck().peek());
assert(a.getTopCard().mesh.getGeometry().Faces[1].Material=="Front");
a.getDeck().draw();
assert(a.getDeck().getCardCount()==2 and b.getDeck().getCardCount()==3);
tRows[4].Settings[1].Facing = "Down";
assert(pile(decks(),1).getTopCard().mesh.getGeometry().Faces[1].Material=="Back");
tRows[4].Settings[1].Recipe = 2;
assert(not pcall(decks));
tRows[4] = nil;
local audience = {Draw={{Profile="First"}}};
tData.Table[2].Settings = {{Recipe=1,Facing="Down",Access={{Scope="Game",Owner="Game",
    Controller="Game",Audiences={audience}}}}};
local function shared(viewer)
    local s = Loader.build(Storage.decode(Storage.encode(tData)),{2,1},viewer,"Draw",true,nil,catalog);
    return s,s.getArea(0).root.getChildZones()[1];
end
local function hand(s,i)
    return s.getArea(i).root.getChildZones()[1].getChildZones()[1].getHandCards();
end
local function checkBacks(individual)
    catalog[id].artwork = {individual=individual,backRow=2};
    catalog[id].rows[2] = {Name="King"};
    tData.Decks[1].rules[2] = {id=id,mode="Card",value="King",label="King",count=1};
    local _,deck = shared(0);
    local seen = {};
    for i=0,3 do
        local card = deck.getTopCard(i);
        assert(card.backRow==(individual and card.row or 2));
        assert(card.mesh.getGeometry().Materials.Back.Texture==card.keys.back);
        seen[card.row] = card.keys;
    end
    assert(seen[1].front~=seen[2].front and (seen[1].back~=seen[2].back)==individual);
    catalog[id].artwork,catalog[id].rows[2],tData.Decks[1].rules[2] = nil,nil,nil;
end
checkBacks(true);
checkBacks(false);
tData.Table[2].Settings[2] = {Surface={{CardFinish="Gloss",GlossStrength=73}}};
local s,d = shared(0);
local fixed,other = shared(2);
local function preview(session,seat,face)
    local cards = {};
    session.preload(seat,function(card,key,side)
        assert(side==face and key==card.keys[side]);
        cards[#cards+1] = card;
    end);
    return cards;
end
local upcoming = preview(s,1,"front");
assert(#upcoming==2 and upcoming[1]==d.getTopCard() and upcoming[2]==d.getTopCard(1));
assert(#preview(s,0)==0 and #preview(s,3)==0 and #preview(fixed,1)==0);
assert(not upcoming[1].instance.isFaceUp());
assert(not fixed.draw(1,other) and not s.draw(1,other));
assert(not s.draw(0,d) and not s.draw(3,d) and not s.draw(1,a));
assert(d.getDeck().getCardCount()==3 and other.getDeck().getCardCount()==3);
for i,seat in ipairs({1,2,1}) do
    local top = d.getDeck().peek();
    assert(s.draw(seat,d));
    assert(#preview(s,seat,"front")==math.min(2,3-i));
    local cards = hand(s,seat);
    assert(cards[#cards].finish=="Gloss" and cards[#cards].strength==73);
    assert(cards[#cards].instance==top and top.isFaceUp() and d.getDeck().getCardCount()==3-i);
end
assert(not s.draw(1,d) and #hand(s,1)==2 and #hand(s,2)==1 and #hand(s,3)==0);
assert(fixed.draw(2,other) and #hand(fixed,2)==1);
local function testDiscard()
    local settings = {Facing="Down",Acceptance=2,Sources={{Profile="First",Object=3}}};
    tData.Table[3] = {Kind="Discard",Name="Discard",X=0,Y=0,Parent=1,Width=160,Height=224,Settings={settings}};
    local rule = {id=id,mode="Match",key="Name",column="Name",value="King",label="King"};
    tData.Decks[2] = {kind="Acceptance",name="Filter",rules={rule}};
    local function attempt(allowed)
        local session,deck = shared(1);
        local pile = session.getArea(0).root.getChildZones()[2];
        local from = session.getArea(1).root.getChildZones()[1].getChildZones()[1];
        assert(session.draw(1,deck));
        local card = hand(session,1)[1];
        assert(not session.discard(2,from,card,pile));
        assert(not session.discard(1,from,card,deck));
        assert(not session.discard(1,from,card,d));
        assert(session.discard(1,from,card,pile)==allowed);
        if (allowed) then
            assert(pile.getTopCard()==card and card.finish=="Gloss" and card.strength==73);
            assert(not card.instance.isFaceUp() and #hand(session,1)==0);
            assert(not session.discard(1,from,card,pile) and pile.getDeck().getCardCount()==1);
        else
            assert(pile.getDeck().isEmpty() and hand(session,1)[1]==card and card.instance.isFaceUp());
        end
    end
    attempt(false);
    settings.Access = {{Audiences={{Place="Everyone",View="Everyone"}}}};
    attempt(false);
    rule.value = "Ace";
    settings.Sources[1].Profile = "Second";
    attempt(false);
    settings.Sources[1].Profile = "First";
    attempt(true);
    settings.Access = nil;
    attempt(false);
    tData.Table[3],tData.Decks[2] = nil,nil;
end
testDiscard();
local function testSpots()
    local settings = {Purpose="Play",Facing="Up",Access={{Scope="Player",Owner="Player",
        Audiences={{Place="Owner",View="Everyone",Select="Owner"}}}}};
    for i=4,7 do
        tRows[i] = {Kind="Discard",Name="Spot "..i,Parent=2,X=(i-4)*190,Y=20,Width=160,Height=224,
            Settings={i==6 and {Purpose="Reserved"} or settings}};
    end
    tRows[8] = {Kind="DMZ",Name="Blocked",Parent=2,X=580,Y=20,Width=50,Height=50};
    tData.Table[3] = {Kind="Discard",Name="Discard",X=0,Y=0,Parent=1,Width=160,Height=224,
        Settings={{Access={{Audiences={{Place="Everyone",View="Everyone"}}}}}}};
    local session,deck = shared(0);
    local function spots(n) return session.getArea(n).root.getChildZones()[1].getChildZones(); end
    local a,b = spots(1),spots(2);
    assert(session.draw(1,deck) and session.draw(1,deck) and session.draw(2,deck));
    local card,second = table.unpack(hand(session,1));
    assert(not session.place(1,a[1],card,b[2]));
    assert(not session.place(1,a[1],card,a[4]) and not session.place(1,a[1],card,a[5]));
    assert(session.place(1,a[1],card,a[2]) and session.place(2,b[1],hand(session,2)[1],b[2]));
    assert(not session.place(1,a[1],second,a[2]) and #hand(session,1)==1);
    assert(not session.turnCard(2,a[2],card,"Flip"));
    assert(session.turnCard(1,a[2],card,"Flip") and not card.instance.isFaceUp());
    assert(session.turnCard(1,a[2],card,"Left") and card.rotation==7);
    assert(session.place(1,a[2],card,a[3]) and not a[2].getTopCard());
    assert(a[3].getTopCard()==card and card.rotation==7 and not card.instance.isFaceUp());
    assert(session.turnCard(1,a[3],card,"Right") and card.rotation==0);
    local discard = session.getArea(0).root.getChildZones()[2];
    assert(session.discard(1,a[3],card,discard) and discard.getTopCard()==card);
    assert(card.finish=="Gloss" and card.instance.isFaceUp());
    for i=4,8 do tRows[i]=nil; end
    tData.Table[3] = nil;
end
testSpots();
local function testArea()
    local style={Stack="Matching",Capacity=2,Direction="Down",Spacing=20};
    tRows[4]={Kind="PlayArea",Name="Row",Parent=2,X=10,Y=10,Width=560,Height=340,
        Settings={{Facing="Up"},{Presentation={style}}}};
    local game,deck=shared(0);
    local objects=game.getArea(1).root.getChildZones()[1].getChildZones();
    local from,area=objects[1],objects[2];
    assert(game.draw(1,deck) and game.draw(1,deck) and game.draw(1,deck));
    local first,second,third=table.unpack(from.getHandCards());
    assert(not game.place(2,from,first,area));
    assert(game.place(1,from,first,area));
    assert(game.place(1,from,second,area,first));
    local slots=area.getPositions();
    assert(#slots==2 and slots[2].z>slots[1].z and slots[2].level==1);
    assert(not game.place(1,from,third,area) and #from.getHandCards()==1);
    assert(game.place(1,area,second,area));
    assert(#area.getPositions()==2 and area.getPositions()[2].level==0);
    area.setStackRule(function(a,b)
        assert(a==second.instance and b==first.instance);
        return {Layer="Behind",Direction="Overlay"};
    end);
    assert(game.place(1,area,second,area,first));
    slots=area.getPositions();
    assert(#slots==2 and slots[1].card==second and slots[1].x==slots[2].x and slots[1].z==slots[2].z);
    assert(game.turnCard(1,area,first,"Flip"));
    assert(#game.getArea(2).root.getChildZones()[1].getChildZones()[2].getPositions()==0);
    style.Stack,style.TargetFilter="Custom","Receiver";
    local test={id=id,mode="Match",key="Name",column="Name",value="King",label="Target"};
    tData.Decks[2]={kind="Acceptance",name="Receiver",rules={test}};
    tData.Grid={{Rules={{Details={{Set=id,Card="Ace",Style={{Direction="Overlay",Layer="Behind"}}}}}}}};
    for _,valid in ipairs({false,true}) do
        if (valid) then test.value="Ace"; end
        local g,d=shared(0);
        assert(g.draw(1,d) and g.draw(1,d));
        local src,dst=table.unpack(g.getArea(1).root.getChildZones()[1].getChildZones());
        local a,b=table.unpack(src.getHandCards());
        assert(g.place(1,src,a,dst));
        assert(g.place(1,src,b,dst,a)==valid);
        if (valid) then
            assert(dst.getPositions()[1].card==b and dst.getPositions()[1].z==dst.getPositions()[2].z);
        else assert(src.getHandCards()[1]==b); end
    end
    tData.Grid,tData.Decks[2],tRows[4]=nil,nil,nil;
end
testArea();
audience.Draw = "2-3";
tRows[3].Settings[1].Spread = {{Capacity=1,Facing="Down"}};
s,d = shared(0);
assert(#preview(s,2,"back")==1);
assert(not s.draw(1,d) and s.draw(2,d) and not s.draw(2,d));
assert(#preview(s,2)==0);
assert(not hand(s,2)[1].instance.isFaceUp() and d.getDeck().getCardCount()==2);
tRows[4] = tRows[3];
s,d = shared(0);
assert(not s.draw(2,d) and d.getDeck().getCardCount()==3);
tRows[4] = nil;
tRows[3].Kind = "Zone";
s,d = shared(0);
assert(not s.draw(2,d) and d.getDeck().getCardCount()==3);
tRows[3].Kind = "Hand";
tRows[3].Parent = 3;
assert(not pcall(build,{1,0},1));
tRows[3].Parent,tRows[3].Width = 2,801;
assert(not pcall(build,{1,0},1));
if (arg[2]) then
    local sCounts = assert(arg[3],"Supply comma-separated counts in profile order.");
    for _,s in ipairs({"0","1"}) do
        local oSession = Loader.open(arg[2],sCounts,s,"Saved game");
        assert(oSession.plan(1).count==oSession.getSeatCount());
    end
end
print("PASS: saved game loader, seat restrictions, independent instances and invalid data.");
