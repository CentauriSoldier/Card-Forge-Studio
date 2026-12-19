--[[!
@fqxn CardForgeEngine.Tests.TableRenderer
@desc Run with Studio Lua and the Engine directory. Uses only in-memory placements.
!]]
local wx = require("wx");
local pRoot = assert(arg[1],"Supply the Engine directory.");
package.path=pRoot.."/?.lua;"..pRoot.."/?/init.lua;"..pRoot.."/../Scripts/Plugins/?.lua;"..pRoot.."/../Scripts/Plugins/?/init.lua;"..pRoot.."/Scripts/Plugins/?.lua;"..pRoot.."/Scripts/Plugins/?/init.lua"
require("LuaEx.init")
require("CoG.load")()
package.path=package.path..";"..pRoot.."/../Scripts/?.lua"

local Loader = require("Scripts.Services.GameLoader");
local Renderer = require("Scripts.Controls.TableRenderer");
local frame = wx.wxFrame(wx.NULL,wx.wxID_ANY,"Table test");
local canvas = wx.wxPanel(frame,wx.wxID_ANY);
frame:SetClientSize(640,480);
frame:Show(true);
wx.wxYield();
local renderer = Renderer.create(canvas,pRoot);
local rows = {{Kind="Player",Name="Player",Width=800,Height=600,X=0,Y=0},
    {Kind="Zone",Name="Internal",Parent=1,X=10,Y=10,Width=720,Height=540}};
local data = {Table={{Kind="Table",Name="Shared",X=0,Y=0,Width=800,Height=600}},
    Profiles={{Name="Seat",Minimum=1,Maximum=8,Objects=rows}}};
local function render(n,angle,light)
    local plan = Loader.build(data,{n},0,"Test",true).plan(1);
    return renderer.render(plan,{angle=angle,zoom=1,panX=0,panY=0,light=light},true);
end
local ok,err = xpcall(function()
    local room = CardForgeEngine.GameRoom();
    local floor = room.getPlaySurface(Loader.build(data,{1},0,"Test",true).plan(1)).Floor;
    assert(floor.Y<0 and floor.Thickness>floor.Bevel and floor.Gap>0);
    assert(floor.Pitch==room.getPlaySurface(Loader.build(data,{8},0,"Test",true).plan(1)).Floor.Pitch);
    local before = render(1,0,1);
    assert(before:byte(1)>0,"No floor outside table.");
    -- Sample a wide strip beyond the solo table. Joints should interrupt
    -- the tile surface, including after changing the camera and returning.
    local w,h = canvas:GetClientSizeWH();
    local plan = Loader.build(data,{1},0,"Test",true).plan(1);
    local wide = renderer.render(plan,{angle=0,zoom=.5,panX=0,panY=0,light=1},true);
    local seams = 0;
    for i=6,w-5 do
        local p = (math.floor(h*.15)*w+i-1)*4+1;
        if (math.min(wide:byte(p-20),wide:byte(p+20))-wide:byte(p)>=3) then seams=seams+1; end
    end
    assert(seams>=2,"Missing tile edges.");
    -- Multisample resolves can round an edge channel one level differently.
    local reset = render(1,0,1);
    local tolerance = renderer.info().Samples==4 and 1 or 0;
    assert(#before==#reset);
    for i=1,#before do
        assert(math.abs(before:byte(i)-reset:byte(i))<=tolerance,"Camera reset changed floor geometry.");
    end
    before = reset;
    rows[2].Name = "Other";
    assert(before==render(1,0,1),"Internal names visible.");
    rows[2].Settings = {{DisplayText="   "}};
    assert(before==render(1,0,1),"Blank caption visible.");
    rows[2].Settings = {{Presentation={{Border="Gold"}}}};
    assert(before~=render(1,0,1),"Missing decorative border.");
    rows[3]={Kind="Discard",Name="Hidden",Parent=2,X=100,Y=20,Width=160,Height=224,
        Settings={{Purpose="Play"},{Presentation={{Guide="Hidden"}}}}};
    rows[2].Settings=nil;
    assert(before==render(1,0,1),"Hidden guide still visible.");
    rows[3].Settings[2].Presentation[1].Guide="Visible";
    assert(before~=render(1,0,1),"Missing visible guide.");
    rows[3]=nil;
    rows[2].Settings = {{DisplayText="Display"}};
    assert(before~=render(1,0,1),"Missing caption.");
    data.Table[2] = {Kind="Deck",Name="Draw",Parent=1,X=100,Y=200,Width=160,Height=224};
    for i,n in ipairs({4,6,8,10,12,16,20,24,100}) do
        rows[#rows+1] = {Kind="D"..n,Name="Die "..i,Parent=2,X=(i-1)*77,Y=100,Width=75,Height=75};
    end
    local id = "01234567-1234-1234-1234-0123456789AB";
    local catalog = {[id]={id=id,name="Set",key="Name",rows={{Name="Test"}}}};
    data.Decks = {{kind="Deck",rules={{id=id,mode="Card",value="Test",label="Test",count=32}}}};
    local function show(facing,denied)
        data.Table[2].Settings = {{Facing=facing,Recipe=1,Access={{Audiences={{View=denied and "Nobody" or "Everyone"}}}}}};
        local p = Loader.build(data,{1},0,"Cards",true,nil,catalog).plan(1);
        local requested;
        local function request(card,key,side)
            assert(not requested and card.row==1 and key==id.."/1/"..side);
            requested = side;
        end
        local pixels = renderer.render(p,{angle=35,zoom=1,panX=0,panY=0,request=request},true);
        assert(requested==((denied or facing=="Down") and "back" or "front"));
        return pixels;
    end
    assert(show("Down")~=show("Up"),"Card facing ignored.");
    assert(show("Down")==show("Up",true),"Denied face visible.");
    data.Table[2].Settings = {{Facing="Down",Recipe=1,Access={{Audiences={{Draw="Everyone"}}}}}};
    rows[#rows+1] = {Kind="Hand",Name="Hand",Parent=2,X=40,Y=240,Width=600,Height=280};
    data.Table[3] = {Kind="Discard",Name="Discard",Parent=1,X=525,Y=200,Width=160,Height=224,
        Settings={{Facing="Up",Access={{Audiences={{View="Everyone",Place="Everyone"}}}}}}};
    data.Table[4] = {Kind="Discard",Name="Spot",Parent=1,X=325,Y=200,Width=160,Height=224,
        Settings={{Facing="Up",Purpose="Play",Access={{Audiences={{View="Everyone",Place="Everyone",Select="Everyone"}}}}}}};
    local session = Loader.build(data,{3},0,"Draw",true,nil,catalog);
    local pile = session.getArea(0).root.getChildZones()[1];
    local p = session.plan(1);
    local area = p.areas[0];
    local v = {angle=0,zoom=1,panX=0,panY=0};
    for _,angle in ipairs({0,25,45}) do
        v.angle,v.zoom,v.panX,v.panY = angle,angle==0 and 1 or .8,24,-12;
        renderer.render(p,v);
        local f,t = 1.65*h,math.rad(angle);
        local dist = (f*math.max((p.maxX-p.minX)/w,(p.maxY-p.minY)/h)/.91
            +(p.maxY-p.minY)*.5*math.sin(t))/v.zoom;
        local dx,dz = 180-area.w/2-area.left,312-area.h/2-area.top;
        local x = area.x+dx*math.cos(area.angle)-dz*math.sin(area.angle)-(p.minX+p.maxX)/2+v.panX*dist/f;
        local z = area.y+dx*math.sin(area.angle)+dz*math.cos(area.angle)-(p.minY+p.maxY)/2+v.panY*dist/(f*math.cos(t));
        local y = 8+32*.30*64/25.4;
        local k = f/(dist-y*math.cos(t)-z*math.sin(t));
        assert(renderer.pick(w/2+x*k,h/2+(z*math.cos(t)-y*math.sin(t))*k)==pile);
        assert(renderer.pick(0,0)~=pile);
    end
    local origin = assert(renderer.origin(pile));
    assert(origin.Flip==math.pi);
    local drawn = pile.getTopCard();
    local warm = {};
    session.preload(1,function(card,key,face)
        assert(face=="front");
        warm[#warm+1] = key;
    end);
    assert(#warm==2 and pile.getTopCard()==drawn and not drawn.instance.isFaceUp());
    assert(session.draw(1,pile));
    local function inspect(n)
        local requested;
        v.viewer = n;
        v.request = function(card,key,side)
            if (card==drawn) then requested=side; end
        end;
        local pixels = renderer.render(p,v,true);
        return pixels,requested;
    end
    local private,side = inspect(1);
    assert(side=="front");
    local hidden,back = inspect(2);
    assert(back==nil and hidden~=private and inspect(0)==hidden);
    local image = wx.wxImage(2,2);
    image:SetRGB(wx.wxRect(0,0,2,2),255,0,0);
    renderer.upload(warm[1],image);
    image:delete();
    assert(inspect(1)~=private and inspect(2)==hidden and inspect(0)==hidden);
    assert(renderer.info().Samples==4 or renderer.info().Samples==0);
    v.home,v.angle,v.panX,v.panY,v.zoom = true,0,0,0,1;
    v.viewer,v.now,v.flights = 1,0,{[drawn]=origin};
    local start,_,moving = renderer.render(p,v,true);
    assert(moving and not v.flights[drawn]);
    v.now = .25;
    local middle = renderer.render(p,v,true);
    v.now = .51;
    local normal,_,busy = renderer.render(p,v,true);
    assert(not busy and start~=middle and middle~=normal);
    local cx,cy = w/2,h*.84;
    assert(select(2,renderer.pick(cx,cy))==drawn);
    v.angle,v.zoom,v.panX,v.panY = 45,2,100,-200;
    inspect(1);
    assert(select(2,renderer.pick(cx,cy))==drawn);
    v.angle,v.zoom,v.panX,v.panY = 0,1,0,0;
    v.pointer = {x=cx,y=cy};
    local _,key,lifting = renderer.render(p,v,true);
    assert(key==drawn and lifting);
    v.now = .8;
    local raised = renderer.render(p,v,true);
    assert(raised~=normal and select(2,renderer.pick(cx,h*.64))==drawn);
    assert(select(2,renderer.pick(w*.16,h*.5))~=drawn);
    for _,seat in ipairs({0,2}) do
        v.viewer = seat;
        local other,preview = renderer.render(p,v,true);
        assert(not preview);
        local old = v.pointer;
        v.pointer = nil;
        assert(other==renderer.render(p,v,true));
        v.pointer = old;
    end
    v.pointer = nil;
    v.viewer = 1;
    drawn.finish,drawn.strength = "Gloss",100;
    local gloss = renderer.render(p,v,true);
    drawn.strength = 0;
    assert(gloss~=renderer.render(p,v,true),"Missing coat.");
    drawn.finish,drawn.strength = "Satin",55;
    local satin = renderer.render(p,v,true);
    drawn.finish,drawn.strength = "Matte",55;
    assert(satin~=renderer.render(p,v,true));
    v.samples = 0;
    local plain = renderer.render(p,v,true);
    assert(renderer.info().Samples==0);
    v.samples = 4;
    local smooth = renderer.render(p,v,true);
    if (renderer.info().Samples==4) then assert(plain~=smooth); end
    frame:SetClientSize(720,540);
    wx.wxYield();
    local resized = renderer.render(p,v,true);
    assert(#resized==720*540*4);
    frame:SetClientSize(w,h);
    wx.wxYield();
    local profile = "The Game Crafter/PokerDeck.lua";
    local cut = require("Architect.Decks").format({profile=profile}).profile;
    local sample = wx.wxImage(100,140);
    sample:SetRGB(wx.wxRect(0,0,100,140),0,0,0);
    require("Windows.Architect.DeckPreview").cut(sample,cut);
    assert(sample:GetAlpha(0,0)==0 and sample:GetAlpha(50,70)==255);
    assert(sample:GetRed(50,70)==0);
    local translucent = wx.wxImage(100,140);
    translucent:SetAlpha(string.rep(string.char(93),100*140));
    require("Windows.Architect.DeckPreview").cut(translucent,cut);
    local alpha,coverage = translucent:GetAlpha(),sample:GetAlpha();
    assert(#alpha==14000 and #coverage==14000);
    for i=1,#alpha do
        assert(alpha:byte(i)==math.floor(93*coverage:byte(i)/255+.5));
    end
    translucent:delete();
    renderer.upload(id.."/1/back",sample);
    sample:delete();
    v.home,v.angle,v.panX,v.panY,v.zoom = false,30,0,0,1;
    local rectangle = inspect(1);
    pile.getTopCard().style = {profile=profile};
    local trimmed = inspect(1);
    assert(trimmed~=rectangle);
    local second = pile.getTopCard();
    assert(session.draw(1,pile));
    inspect(1);
    v.now = 1.3;
    inspect(1);
    assert(select(2,renderer.pick(cx-36,cy))==drawn);
    assert(select(2,renderer.pick(cx+36,cy))==second);
    assert(inspect(2)==inspect(0));
    v.home,v.angle,v.zoom = false,0,1;
    inspect(1);
    local dest = session.getArea(0).root.getChildZones()[2];
    local function locate(target)
        for y=0,h-1,3 do
            for x=0,w-1,3 do
                if (renderer.boardPick(x,y)==target) then return x,y; end
            end
        end
    end
    local x,y = locate(dest);
    assert(x and y);
    local hand = renderer.pick(cx-36,cy);
    v.grip = assert(renderer.grip(drawn,x,y));
    local held = inspect(1);
    assert(not session.discard(1,hand,drawn,pile));
    v.grip = nil;
    local _,_,returning = renderer.render(p,v,true);
    assert(returning);
    v.now = 1.6;
    assert(inspect(1)~=held);
    v.grip = assert(renderer.grip(drawn,x,y));
    inspect(1);
    assert(session.discard(1,hand,drawn,renderer.boardPick(x,y)));
    v.drop,v.grip = v.grip,nil;
    v.drop.start,v.drop.pile = v.now,dest;
    v.now = 1.75;
    local airborne,_,_,landing = renderer.render(p,v,true);
    assert(landing);
    v.now = 2;
    local settled,_,_,pending = renderer.render(p,v,true);
    assert(not pending and airborne~=settled and dest.getTopCard()==drawn);
    assert(select(2,renderer.pick(cx,cy))==second);
    v.drop = nil;
    v.pointer = {x=x,y=y};
    local _,preview = renderer.render(p,v,true);
    assert(preview==drawn.keys.front);
    -- The test front is solid red and square. Put the pile below the pointer
    -- at several screen positions without changing which side is preferred.
    local center = renderer.origin(dest);
    local function checkPreview(px,py,side,right)
        v.panX,v.panY = px-center.X,py-center.Y;
        v.pointer,v.previewSide = {x=px,y=py},side;
        local pixels,key = renderer.render(p,v,true);
        assert(key==drawn.keys.front);
        local col = math.floor(w*(right and .80 or .20));
        local r,g,b = pixels:byte((math.floor(h/2)*w+col)*4+1,(math.floor(h/2)*w+col)*4+3);
        assert(r==255 and g==0 and b==0,"Preview on wrong side.");
    end
    checkPreview(w*.49,h*.5,nil,false);
    assert(not renderer.previewMoves(w*.51,h*.5));
    assert(not renderer.previewMoves(w*.2,h*.1));
    assert(renderer.previewMoves(w*.2,h*.5));
    checkPreview(w*.2,h*.5,nil,true);
    assert(not renderer.previewMoves(w*.455+2,h*.5));
    assert(renderer.previewMoves(w*.455+16,h*.5));
    checkPreview(w*.51,h*.5,nil,false);
    checkPreview(w*.2,h*.5,"Right",true);
    checkPreview(w*.8,h*.5,"Right",false);
    checkPreview(w*.8,h*.1,"Right",true);
    v.panX,v.panY,v.previewSide = 0,0,nil;
    local spot = session.getArea(0).root.getChildZones()[3];
    v.pointer,v.margin = nil,.32;
    assert(session.place(1,hand,second,spot));
    local face = inspect(1);
    local origin = assert(renderer.origin(spot));
    assert(renderer.pick(origin.X,origin.Y)==spot);
    assert(session.turnCard(1,spot,second,"Right"));
    local rotated = inspect(1);
    assert(rotated~=face);
    assert(session.turnCard(1,spot,second,"Flip"));
    assert(inspect(1)~=rotated);
    assert(not select(2,renderer.pick(origin.X,origin.Y)));
    assert(session.discard(1,spot,second,dest));
    assert(dest.getTopCard()==second and not spot.getTopCard());
    data.Table[3]={Kind="PlayArea",Name="Area",Parent=1,X=275,Y=60,Width=500,Height=450,
        Settings={{Facing="Up",Access={{Audiences={{View="Everyone",Place="Everyone",Select="Everyone"}}}}},
            {Presentation={{Guide="Hidden",Stack="Any"}}}}};
    data.Table[4]=nil;
    local multi=Loader.build(data,{3},0,"Area",true,nil,catalog);
    local pack,area=table.unpack(multi.getArea(0).root.getChildZones());
    local handArea=multi.getArea(1).root.getChildZones()[1].getChildZones()[#rows-2];
    local plan=multi.plan(1);
    v.pointer,v.drop,v.grip,v.home=nil,nil,nil,false;
    renderer.render(plan,v,true);
    assert(multi.draw(1,pack) and multi.draw(1,pack));
    local one,two=table.unpack(handArea.getHandCards());
    assert(multi.place(1,handArea,one,area) and multi.place(1,handArea,two,area));
    renderer.render(plan,v,true);
    for _,card in ipairs({one,two}) do
        local point=assert(renderer.origin(card));
        assert(select(3,renderer.boardPick(point.X,point.Y))==card);
        assert(renderer.grip(card,point.X,point.Y,area));
    end
    assert(multi.place(1,area,two,area,one));
    renderer.render(plan,v,true);
    data.Table[4] = nil;
    data.Table[3] = nil;
    rows[#rows] = nil;
    data.Table[2].Settings = nil;
    for _,n in ipairs({1,2,3,4,8}) do
        local top = render(n,0,1);
        assert(top~=render(n,35,1),"Tilt did not affect rendering.");
        local dark = render(n,35,0);
        assert(#dark==#top and #dark>0);
        local lit = 0;
        for i=1,#dark,4 do
            local r,g,b = dark:byte(i,i+2);
            assert(r+g+b==0,"Unlit surface visible.");
            if (top:byte(i)>0) then lit=lit+1; end
        end
        assert(lit>#top/40,"Missing surface.");
    end
end,debug.traceback);
renderer.close();
frame:Destroy();
wx.wxYield();
if (not ok) then io.stderr:write(tostring(err),"\n"); os.exit(1); end
print("PASS: captions, dice meshes, seating polygon, tilt, hand privacy, trim and blackout.");
os.exit(0);
