--[[!
@fqxn CardForgeEngine.Pages.Game
@desc Render a live placement tree on the Engine's dedicated OpenGL surface.
    The selected seat can request a shared draw from the session.
!]]
local wx = require("wx");
local TableRenderer = require("Scripts.Controls.TableRenderer");
local Game = {};

function Game.create(oParent,oSession,pRoot)
    local panel = wx.wxPanel(oParent,wx.wxID_ANY);
    local body = wx.wxBoxSizer(wx.wxVERTICAL);
    local bar = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local nViewer = oSession.getViewer();
    local tNames = {"All seats"};
    for i = 1,oSession.getSeatCount() do
        tNames[i+1] = "Seat "..i.." - "..oSession.getArea(i).name;
    end
    local choice = wx.wxChoice(panel,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxDefaultSize,tNames);
    choice:SetSelection(nViewer);
    choice:Enable(nViewer == 0);
    local fit = wx.wxButton(panel,wx.wxID_ANY,"Fit table");
    local exitTest = wx.wxButton(panel,wx.wxID_ANY,"Exit Test");
    exitTest:SetToolTip("Close this test and return to Architect (Esc).");
    exitTest:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function() oParent:Close(); end);
    bar:Add(exitTest,0,wx.wxRIGHT,8);
    bar:Add(choice,0,wx.wxALIGN_CENTER_VERTICAL);
    bar:Add(fit,0,wx.wxLEFT,8);
    local home = wx.wxButton(panel,wx.wxID_ANY,"Home");
    bar:Add(home,0,wx.wxLEFT,6);
    bar:Add(wx.wxStaticText(panel,wx.wxID_ANY,"Tilt"),0,wx.wxALIGN_CENTER_VERTICAL+wx.wxLEFT,12);
    local angle = wx.wxSlider(panel,wx.wxID_ANY,0,0,45);
    bar:Add(angle,0,wx.wxALIGN_CENTER_VERTICAL+wx.wxLEFT,4);
    local INI = require("Plugins.INI");
    local root = os.getenv("LOCALAPPDATA");
    local folder = root and root.."/Card Forge Engine";
    local preferences = folder and folder.."/Preferences.ini";
    local side = wx.wxChoice(panel,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxDefaultSize,{"Left","Right"});
    side:SetSelection(0);
    if (preferences and wx.wxFileExists(preferences)) then
        local ok,saved = pcall(INI.GetValue,preferences,"Display","PreviewSide");
        if (ok and saved=="Right") then side:SetSelection(1); end
    end
    side:SetToolTip("Preferred side for table card previews. Moves aside when it would cover the pointer.");
    bar:Add(wx.wxStaticText(panel,wx.wxID_ANY,"Preview"),0,wx.wxALIGN_CENTER_VERTICAL+wx.wxLEFT,12);
    bar:Add(side,0,wx.wxALIGN_CENTER_VERTICAL+wx.wxLEFT,4);
    local status = wx.wxStaticText(panel,wx.wxID_ANY,"Wheel zoom  /  Edge, WASD or middle drag pan  /  Shift tilt  /  F11 fullscreen",wx.wxDefaultPosition,wx.wxSize(50,-1),wx.wxST_NO_AUTORESIZE);
    body:Add(bar,0,wx.wxEXPAND+wx.wxALL,8);
    local canvas = wx.wxPanel(panel,wx.wxID_ANY,wx.wxDefaultPosition,wx.wxDefaultSize,wx.wxBORDER_NONE+wx.wxWANTS_CHARS);
    canvas:SetBackgroundStyle(wx.wxBG_STYLE_PAINT);
    local log = require("Scripts.Controls.GameLog").create(panel,canvas,tNames,nViewer,oSession.isDevelopment());
    bar:Add(log.Button,0,wx.wxLEFT,8);
    bar:Add(status,1,wx.wxALIGN_CENTER_VERTICAL+wx.wxLEFT,12);
    local view = wx.wxBoxSizer(wx.wxHORIZONTAL);
    view:Add(canvas,1,wx.wxEXPAND);
    view:Add(log.Control,0,wx.wxEXPAND);
    body:Add(view,1,wx.wxEXPAND);
    local function failure(summary,detail)
        status:SetLabel(summary);
        log.failure(summary,detail);
    end
    local function outcome(ok,changed,message,fallback)
        if (not ok) then failure(fallback,changed); return; end
        status:SetLabel(message);
        log.game(message,not changed);
    end
    panel:SetSizer(body);

    side:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,function()
        local ok,detail = pcall(function()
            assert(folder and (wx.wxDirExists(folder) or wx.wxMkdir(folder)));
            assert(INI.SetValue(preferences,"Display","PreviewSide",side:GetStringSelection()));
        end);
        if (not ok) then failure("Preview side changed for this session only.",detail); end
        canvas:SetFocus();
        canvas:Refresh(false);
    end);
    local plan = oSession.plan(math.max(1,nViewer));
    local function fanMargin()
        if (nViewer==0) then return 0; end
        local function hasHand(root)
            for _,child in ipairs(root.getChildZones()) do
                if (child.getKind()=="Hand" or hasHand(child)) then return true; end
            end
            return false;
        end
        return hasHand(oSession.getArea(nViewer).root) and .32 or 0;
    end
    local margin = fanMargin();
    local zoom,panX,panY = 1,0,0;
    local drag,failed,click,pointer,hovered;
    local ready,focused = false,false;
    local renderer = TableRenderer.create(canvas,pRoot);
    local artwork = require("Scripts.Services.CardArtwork").create(pRoot,renderer.upload,function(reason)
        if (reason) then failure("Card image unavailable.",reason); end
        canvas:Refresh(false);
    end,panel);
    local refill = true;
    local flights = {};
    local grip,drop;
    local motion = wx.wxTimer(canvas,wx.wxNewId());
    local elapsed = wx.wxStopWatch();
    canvas:Connect(motion:GetId(),wx.wxEVT_TIMER,function() canvas:Refresh(false); end);
    local function render()
        local w,h = canvas:GetClientSizeWH();
        if (not renderer or failed or w<2 or h<2) then return; end
        local _,preview,moving,landing = renderer.render(plan,{grip=grip,drop=drop,now=elapsed:Time()/1000,flights=flights,zoom=zoom,panX=panX,panY=panY,home=focused,margin=margin,
            angle=angle:GetValue(),viewer=nViewer,request=artwork.request,pointer=pointer,previewSide=side:GetStringSelection()});
        if (not landing) then drop=nil; end
        hovered = preview;
        if (moving) then motion:Start(16,true); end
        ready = true;
        if (refill) then
            refill = false;
            artwork.preload(oSession,nViewer);
        end
    end

    canvas:Connect(wx.wxEVT_PAINT,function()
        local dc = wx.wxPaintDC(canvas);
        local bOK,v = pcall(render);
        dc:delete();
        if (not bOK) then failed = tostring(v); failure("Table rendering failed.",failed); end
    end);
    canvas:Connect(wx.wxEVT_ERASE_BACKGROUND,function() end);
    canvas:Connect(wx.wxEVT_SIZE,function(e) canvas:Refresh(false); e:Skip(); end);
    canvas:Connect(wx.wxEVT_MOUSEWHEEL,function(e)
        local w,h = canvas:GetClientSizeWH();
        local x,y = e:GetX()-w/2,e:GetY()-h*(1-margin)/2;
        local n = math.max(.5,math.min(20,zoom*(e:GetWheelRotation()>0 and 1.2 or 1/1.2)));
        panX,panY = x+(panX-x)*n/zoom,y+(panY-y)*n/zoom;
        zoom = n;
        canvas:Refresh(false);
    end);
    local keys = {};
    local directions = {[87]={0,1},[65]={1,0},[83]={0,-1},[68]={-1,0}};
    local clock = wx.wxStopWatch();
    local timer = wx.wxTimer(canvas,wx.wxNewId());
    local last,edge;
    local function startPan()
        if (not timer:IsRunning()) then
            last = clock:Time();
            timer:Start(16);
        end
    end
    local function clearEdge()
        edge = nil;
        if (not next(keys)) then timer:Stop(); end
    end
    local function trackEdge(x,y)
        local w,h = canvas:GetClientSizeWH();
        local band = math.min(20,math.min(w,h)*.04);
        if (drag or click or failed or not renderer or band<1 or x<0 or y<0 or x>=w or y>=h
            or not oParent:IsActive()) then clearEdge(); return; end
        local dx = math.max(0,band-x)-math.max(0,x-w+1+band);
        local dy = math.max(0,band-y)-math.max(0,y-h+1+band);
        if (dx==0 and dy==0) then clearEdge(); return; end
        edge = {dx/band,dy/band};
        startPan();
    end
    local function stopPan()
        timer:Stop();
        keys,edge = {},nil;
    end
    local function pan()
        local now = clock:Time();
        local elapsed = math.min(60,now-last);
        last = now;
        if (drag or failed or not renderer) then return; end
        if (not oParent:IsActive()) then stopPan(); return; end
        local dx,dy = 0,0;
        if (edge) then dx,dy = edge[1],edge[2]; end
        for _,v in pairs(keys) do dx,dy = dx+v[1],dy+v[2]; end
        if (dx==0 and dy==0) then return; end
        local w,h = canvas:GetClientSizeWH();
        local step = math.min(w,h)*.65*elapsed/1000/math.max(1,math.sqrt(dx*dx+dy*dy));
        panX,panY = panX+dx*step,panY+dy*step;
        canvas:Refresh(false);
    end
    canvas:Connect(timer:GetId(),wx.wxEVT_TIMER,pan);
    canvas:Connect(wx.wxEVT_KEY_DOWN,function(e)
        local key = e:GetKeyCode();
        local action = ({[70]="Flip",[81]="Left",[69]="Right"})[key];
        if (action and pointer and renderer and not failed and not drop and not grip and not drag
            and not e:ControlDown() and not e:AltDown() and not e:MetaDown()) then
            local source,_,picked = renderer.pick(pointer.x,pointer.y);
            if (source and source.getPurpose()=="Play" and picked) then
                local card = picked;
                local turn = renderer.grip(card,nil,nil,source);
                if (turn) then
                    local ok,changed,reason = pcall(oSession.turnCard,nViewer,source,card,action);
                    outcome(ok,changed,reason,"Card action failed.");
                    if (ok and changed) then
                        turn.start,turn.pile = elapsed:Time()/1000,source;
                        drop = turn;
                        canvas:Refresh(false);
                    end
                end
                return;
            end
        end
        if (not directions[key] or e:ControlDown() or e:AltDown() or e:MetaDown() or not renderer) then
            e:Skip();
            return;
        end
        startPan();
        keys[key] = directions[key];
    end);
    canvas:Connect(wx.wxEVT_KEY_UP,function(e)
        local key = e:GetKeyCode();
        if (not keys[key]) then e:Skip(); return; end
        pan();
        keys[key] = nil;
        if (not next(keys) and not edge) then stopPan(); end
    end);
    canvas:Connect(wx.wxEVT_KILL_FOCUS,function(e) stopPan(); e:Skip(); end);
    local function clearHover()
        pointer = nil;
        if (hovered) then hovered=nil; canvas:Refresh(false); end
    end
    canvas:Connect(wx.wxEVT_LEAVE_WINDOW,function(e) clearEdge(); clearHover(); e:Skip(); end);
    local function beginDrag(e,bMiddle)
        if (drag or grip or (not bMiddle and not wx.wxGetKeyState(wx.WXK_SPACE))) then e:Skip(); return; end
        canvas:SetFocus();
        clearEdge();
        clearHover();
        drag = {x=e:GetX()-panX,y=e:GetY()-panY,middle=bMiddle,
            tilt=bMiddle and e:ShiftDown(),start=e:GetY(),angle=angle:GetValue()};
        if (not canvas:HasCapture()) then canvas:CaptureMouse(); end
    end
    canvas:Connect(wx.wxEVT_LEFT_DOWN,function(e)
        clearEdge();
        click = nil;
        if (drag or wx.wxGetKeyState(wx.WXK_SPACE)) then beginDrag(e,false); return; end
        canvas:SetFocus();
        if (not renderer or failed) then return; end
        local o,card,picked = renderer.pick(e:GetX(),e:GetY());
        if (o and o.getPurpose()=="Play") then card = picked; end
        if (not drop and o and (o.getKind()=="Hand" or o.getPurpose()=="Play") and card) then
            if (nViewer==0 or not o.allows("Select",nViewer,oSession.getArea(nViewer).name)) then
                outcome(true,false,"This seat cannot select that card.");
                return;
            end
            grip = renderer.grip(card,e:GetX(),e:GetY(),o);
            if (grip) then
                grip.hand = o;
                clearHover();
                if (not canvas:HasCapture()) then canvas:CaptureMouse(); end
                canvas:Refresh(false);
            end
            return;
        end
        if (o and o.getKind()=="Deck" and o.getSeat()==0) then
            click = {source=o,x=e:GetX(),y=e:GetY()};
        end
    end);
    canvas:Connect(wx.wxEVT_MIDDLE_DOWN,function(e) click=nil; beginDrag(e,true); end);
    canvas:Connect(wx.wxEVT_MOTION,function(e)
        trackEdge(e:GetX(),e:GetY());
        if (click and (math.abs(e:GetX()-click.x)>4 or math.abs(e:GetY()-click.y)>4)) then click=nil; end
        if (grip) then
            grip.x,grip.y = e:GetX(),e:GetY();
            canvas:Refresh(false);
            return;
        end
        if (not drag) then
            if (renderer and not failed) then
                local x,y = e:GetX(),e:GetY();
                local _,key = renderer.pick(x,y);
                pointer = {x=x,y=y};
                if (key~=hovered or renderer.previewMoves(x,y)) then canvas:Refresh(false); end
            end
            e:Skip();
            return;
        end
        if (drag.tilt) then
            angle:SetValue(math.max(0,math.min(45,math.floor(drag.angle+(e:GetY()-drag.start)/4))));
        else
            panX,panY = e:GetX()-drag.x,e:GetY()-drag.y;
        end
        canvas:Refresh(false);
    end);
    local function endDrag(e,bMiddle)
        if (not drag or drag.middle~=bMiddle) then e:Skip(); return; end
        drag = nil;
        if (canvas:HasCapture()) then canvas:ReleaseMouse(); end
    end
    canvas:Connect(wx.wxEVT_LEFT_UP,function(e)
        clearEdge();
        if (grip) then
            local held = grip;
            grip = nil;
            if (canvas:HasCapture()) then canvas:ReleaseMouse(); end
            held.x,held.y = e:GetX(),e:GetY();
            local w,h = canvas:GetClientSizeWH();
            if (renderer and not failed and held.x>=0 and held.x<w and held.y>=0 and held.y<h) then
                pointer = {x=held.x,y=held.y};
                local dest,_,target = renderer.boardPick(held.x,held.y);
                local ok,moved,reason = pcall(oSession.place,nViewer,held.hand,held.card,dest,target);
                outcome(ok,moved,reason,"Card placement failed.");
                if (ok and moved) then
                    held.pile,held.start = dest,elapsed:Time()/1000;
                    drop,refill = held,true;
                end
            end
            if (held.board and not drop) then
                held.pile,held.start = held.hand,elapsed:Time()/1000;
                drop = held;
            end
            canvas:Refresh(false);
            return;
        end
        local pending = click;
        click = nil;
        if (not pending) then endDrag(e,false); return; end
        if (not renderer or failed or math.abs(e:GetX()-pending.x)>4 or math.abs(e:GetY()-pending.y)>4
            or renderer.pick(e:GetX(),e:GetY())~=pending.source) then return; end
        local ok,drawn,message,card,face = pcall(oSession.draw,nViewer,pending.source);
        outcome(ok,drawn,message,"Draw failed.");
        if (ok and drawn) then
            -- A newly exposed deck back would otherwise queue ahead of the hand.
            local origin = renderer.origin(pending.source);
            if (origin) then flights[card] = origin; end
            artwork.request(card,card.keys[face],face);
            refill = true;
            canvas:Refresh(false);
        end
    end);
    canvas:Connect(wx.wxEVT_MIDDLE_UP,function(e) endDrag(e,true); end);
    canvas:Connect(wx.wxEVT_MOUSE_CAPTURE_LOST,function()
        clearEdge();
        drag,click,grip = nil,nil,nil;
        canvas:Refresh(false);
    end);

    local function reset(bHome)
        clearEdge();
        canvas:SetFocus();
        focused = bHome==true;
        angle:SetValue(0);
        zoom,panX,panY = 1,0,0;
        canvas:Refresh(false);
    end
    angle:Connect(wx.wxEVT_COMMAND_SLIDER_UPDATED,function() canvas:Refresh(false); end);
    home:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function() reset(true); end);
    fit:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,reset);
    choice:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,function()
        click = nil;
        status:SetLabel("Select a shared deck to draw.");
        refill = true;
        clearHover();
        flights,grip,drop = {},nil,nil;
        if (canvas:HasCapture()) then canvas:ReleaseMouse(); end
        nViewer = choice:GetSelection();
        log.setViewer(nViewer);
        margin = fanMargin();
        plan = oSession.plan(math.max(1,nViewer));
        reset();
    end);
    local function dispose(onDrained)
        grip,drop = nil,nil;
        motion:Stop();
        stopPan();
        drag = nil;
        if (canvas:HasCapture()) then canvas:ReleaseMouse(); end
        if (renderer) then renderer.close(); renderer = nil; end
        return artwork.close(onDrained);
    end
    return {Log=log,failure=failure,Control=panel,Canvas=canvas,Selector=choice,PreviewSide=side,Home=home,Fit=fit,Angle=angle,dispose=dispose,render=render,
        rendered=function() return ready and not failed,failed; end};
end

return Game;
