--[[!
@fqxn CFS.Windows.Architect.Throws
@desc Local dice preview. Positions are relative to the containing zone. A throw updates only preview state and the die result.
!]]
local wx = require("wx");
local Mesh = require("Windows.Architect.DieMesh");
local Physics = require("Architect.DicePhysics");
local Throws = {};

--[[!
@fqxn CFS.Windows.Architect.Throws.create
@desc Attaches a throw timer to the canvas. One pointer can hold one die at a time.
!]]
function Throws.create(dCanvas, fStatus, tDice)
    local oClock = wx.wxStopWatch();
    local oTimer = wx.wxTimer(dCanvas, wx.wxNewId());
    local tBodies = {};
    local tPreview, tHeld, tFlying = {}, nil, nil;
    local tGroup, oRoll, bWaiting = {}, nil, false;
    local Layout = require("Architect.Layout");

    local function body(oDie, oArea, x, y, w, h, bTemporary)
        local r = oArea.getBounds();
        local f = Mesh.get(oDie.getSides())[oDie.getFace()];
        local v = {die=oDie, area=oArea, x=x, y=y, w=w, h=h, size=math.min(w,h),
            maxX=r[3]-w, maxY=r[4]-h, rotation=Physics.orientation(f.yaw,f.pitch),
            yaw=f.yaw, pitch=f.pitch, vx=0, vy=0, height=0, temporary=bTemporary};
        Physics.prepare(v,oDie.getMaterial(),oDie.getSides(),Mesh.get(oDie.getSides()));
        tPreview[oDie] = v;
        return v;
    end

    local function placed(oZone)
        local d = tDice[oZone];
        local p = d.getPool();
        local a = p and p.getParentZone() or oZone.getParentZone();
        local t = oZone.getBounds();
        local r = p and p.getBounds() or {0,0};
        local v = tPreview[d];
        return body(d,a,v and v.x or t[1]+r[1],v and v.y or t[2]+r[2],t[3],t[4],false);
    end

    local function finish(bCancel)
        if (bCancel) then
            oRoll.cancel();
            fStatus("Roll cancelled.");
        else
            oRoll.complete(function(tResult)
                local tFaces = {};
                for i,t in ipairs(tResult.values) do tFaces[i] = tostring(t.face); end
                local sBonus = tResult.modifier ~= 0 and string.format(" %+d",tResult.modifier) or "";
                fStatus("Rolled "..table.concat(tFaces,", ")..sBonus.." = "..tResult.total);
            end);
        end
        for _,s in ipairs(tGroup) do
            local p = s.die.getPool();
            if (bCancel or s.temporary or (p and p.getDelay() == 0)) then
                tPreview[s.die] = nil;
            elseif (p and p.getDelay() > 0) then
                s.due = oClock:Time()+1000*p.getDelay();
            end
        end
        tFlying, tBodies, tGroup, oRoll, bWaiting = nil, {}, {}, nil, false;
        dCanvas:Refresh(false);
    end

    local function launch()
        tBodies = {};
        for _,i in ipairs(oRoll.pending()) do
            local s = tGroup[i];
            s.invalid = false;
            Physics.toss(s);
            tBodies[#tBodies+1] = s;
        end
        bWaiting = false;
        tFlying = {last=oClock:Time(), started=oClock:Time()};
        fStatus(#tBodies == 1 and "Rolling one die..." or "Rolling "..#tBodies.." dice...");
        oTimer:Start(16);
    end

    local function request(oArea, sText)
        if (oRoll or tHeld) then return false; end
        local p = class.isa(oArea,CFS.Architect.DicePool) and oArea or nil;
        local a = p and p.getParentZone() or oArea;
        local s = sText:lower():gsub("%s",""):gsub("^d","1d");
        local nCount,nSides,sBonus = s:match("^(%d+)d(%d+)(.*)$");
        local bAll = p and s == "all";
        local nSize = nSides and Layout.dieSize("D"..nSides);
        nCount,nSides = tonumber(nCount),tonumber(nSides);
        if (not bAll and (not nSize or nCount < 1 or nCount > 50 or
            (sBonus ~= "" and not sBonus:match("^[+-]%d%d?%d?%d?%d?%d?$")))) then
            fStatus("Use 1 to 50 supported dice and an optional whole modifier, for example 2d6+5.");
            return false;
        end
        local r = a.getBounds();
        if (nSize and nSize > math.min(r[3],r[4])) then fStatus("The zone is too small for that die."); return false; end
        local tSelected = {};
        if (p) then
            for _,z in ipairs(p.getChildZones()) do
                local d = tDice[z];
                if (d and not z.isLocked() and not d.isReserved() and (bAll or d.getSides() == nSides)) then
                    table.insert(tSelected,z);
                    if (#tSelected == nCount) then break; end
                end
            end
        end
        if (bAll and #tSelected == 0) then fStatus("No available dice. Right-click to request a roll."); return false; end
        oRoll = CFS.Architect.Roll(tonumber(sBonus) or 0);
        for _,z in ipairs(tSelected) do
            oRoll.add(tDice[z],false);
            table.insert(tGroup,placed(z));
        end
        local t = p and p.getBounds() or r;
        for i = #tGroup+1,nCount or #tGroup do
            local d = CFS.Architect.Die(nSides,"Temporary D"..nSides.." "..i);
            d.setPool(p);
            oRoll.add(d,true);
            local x = (p and t[1] or 0)+(t[3]-nSize)/2;
            local y = (p and t[2] or 0)+(t[4]-nSize)/2;
            tGroup[i] = body(d,a,math.max(0,math.min(x,r[3]-nSize)),math.max(0,math.min(y,r[4]-nSize)),nSize,nSize,true);
        end
        launch();
        return true;
    end

    local function options(oZone, oDie)
        if (tHeld) then return; end
        local p = oDie and oDie.getPool() or nil;
        local a = p or oZone;
        local tChoices, tActions = {}, {};
        local function add(s,f)
            table.insert(tChoices,s);
            tActions[s] = f;
        end
        if (oRoll) then
            if (bWaiting) then add("Reroll Required",launch); end
            add("Cancel Roll",function() finish(true); end);
        else
            if (not oDie or p) then
                add("Request Roll...",function()
                    local s = wx.wxGetTextFromUser("Enter a roll, for example 2d6+5 or 1d20. Missing dice are temporary.","Roll Dice","2d6+5",dCanvas);
                    if (s ~= "") then request(a,s); end
                end);
            end
            if (class.isa(a,CFS.Architect.DicePool)) then
                if (p) then add("Return This Die",function() tPreview[oDie] = nil; end); end
                add("Roll All",function() request(a,"all"); end);
                add("Return All",function()
                    for d in pairs(tPreview) do if (d.getPool() == a) then tPreview[d] = nil; end end
                end);
            end
        end
        if (#tChoices == 0) then return; end
        local oPending = oRoll;
        local d = wx.wxSingleChoiceDialog(dCanvas,"Choose a dice action.","Dice",tChoices);
        local s = d:ShowModal() == wx.wxID_OK and tChoices[d:GetSelection()+1];
        d:Destroy();
        if (oPending == oRoll and tActions[s]) then tActions[s](); dCanvas:Refresh(false); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.shake
    @desc Samples the held pose directly from pickup time even when mouse events delay the timer.
    !]]
    local function shake(s)
        Physics.hold(s,(oClock:Time()-s.grab)/1000);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.begin
    @desc Captures the pointer offset and the initial face orientation.
    !]]
    local function begin(tItem, nX, nY, nScale)
        if (oRoll or tHeld) then return; end
        local oDie = tItem.die;
        local s = placed(tItem.zone);
        tBodies = {s};
        if (not oDie.getPool()) then
            for _,z in ipairs(s.area.getChildZones()) do
                if (tDice[z] and tDice[z] ~= oDie) then
                    local v = placed(z);
                    v.rest, v.vz = true, 0;
                    table.insert(tBodies,v);
                end
            end
        end
        s.restRotation = s.rotation;
        Physics.pickup(s);
        s.startX, s.startY, s.mouseX, s.mouseY = s.x, s.y, nX, nY;
        s.scale, s.last, s.vx, s.vy = nScale, oClock:Time(), 0, 0;
        s.held, s.grab, s.height = true, s.last, s.size*0.15;
        tHeld = s;
        shake(s);
        oTimer:Start(16);
        dCanvas:Refresh(false);
        dCanvas:CaptureMouse();
        fStatus("Release to roll "..oDie.getName());
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.move
    @desc Samples velocity in table units per second, limiting abrupt spikes from short events.
    !]]
    local function move(nX, nY)
        local s = tHeld;
        if (not s) then return; end
        local nNow = oClock:Time();
        local dt = math.max(8, nNow - s.last) / 1000;
        local x = math.max(0, math.min(s.maxX, s.startX + (nX - s.mouseX) / s.scale));
        local y = math.max(0, math.min(s.maxY, s.startY + (nY - s.mouseY) / s.scale));
        s.vx, s.vy = 0.35*s.vx + 0.65*(x-s.x)/dt, 0.35*s.vy + 0.65*(y-s.y)/dt;
        s.x, s.y, s.last = x, y, nNow;
        shake(s);
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.release
    @desc Releases the concealed die with hand spin and pointer momentum.
    !]]
    local function release(bCancel)
        local s = tHeld;
        if (not s) then return; end
        shake(s);
        tHeld = nil;
        if (dCanvas:HasCapture()) then dCanvas:ReleaseMouse(); end
        s.held, s.shake = false, 0;
        if (bCancel) then
            s.rotation, s.height = s.restRotation, 0;
            fStatus("Throw cancelled.");
            s.x, s.y = s.startX, s.startY;
            if (s.die.getPool() and s.die.getPool().getDelay() >= 0) then
                s.due = oClock:Time()+1000*s.die.getPool().getDelay();
            end
            dCanvas:Refresh(false);
            return;
        end
        local nNow = oClock:Time();
        local nSpeed = math.sqrt(s.vx*s.vx + s.vy*s.vy);
        local nFactor = math.min(1, 1800/math.max(1, nSpeed)) * math.exp(-(nNow-s.last)/100);
        s.vx, s.vy = s.vx*nFactor, s.vy*nFactor;
        Physics.launch(s);
        s.last = nNow;
        oRoll = CFS.Architect.Roll(0);
        oRoll.add(s.die,false);
        tGroup = {s};
        tFlying = {last=nNow,started=nNow};
        fStatus("Rolling "..s.die.getName().."...");
        oTimer:Start(16);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.tick
    @desc Refreshes pickup and advances all bodies until the physical simulation reports rest.
    !]]
    local function tick()
        local nNow = oClock:Time();
        local bTimer = false;
        for d,v in pairs(tPreview) do
            if (v.due and nNow >= v.due) then
                tPreview[d] = nil;
                dCanvas:Refresh(false);
            elseif (v.due) then bTimer = true; end
        end
        if (tHeld) then
            shake(tHeld);
            dCanvas:Refresh(false);
            return;
        end
        local s = tFlying;
        if (not s) then
            if (not bTimer) then oTimer:Stop(); end
            return;
        end
        local dt = math.min(0.1,(nNow-s.last)/1000);
        s.last = nNow;
        if (Physics.advance(tBodies,dt) or nNow-s.started >= 12000) then
            tFlying = nil;
            for _,i in ipairs(oRoll.pending()) do
                local v = tGroup[i];
                local nFace = Physics.result(v);
                if (nFace) then oRoll.settle(i,nFace); else v.invalid = true; end
            end
            for _,v in ipairs(tBodies) do
                if (not v.die.isReserved()) then
                    local nFace = Physics.result(v);
                    if (nFace) then v.die.recordLanding(nFace); end
                end
            end
            if (#oRoll.pending() == 0) then
                finish(false);
            else
                bWaiting = true;
                fStatus("Reroll Required. Right-click to retry the marked dice or cancel.");
            end
        end
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.reset
    @desc Stops timers and clears transient positions on leaving preview.
    !]]
    local function reset()
        release(true);
        if (oRoll) then finish(true); end
        oTimer:Stop();
        tFlying, tPreview, tBodies = nil, {}, {};
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.state
    @desc Returns the temporary pose and projected height for one die.
    !]]
    local function state(oDie, nScale)
        local s = tPreview[oDie];
        if (s and s.held) then shake(s); end
        if (s) then s.lift = s.height*nScale; end
        return s;
    end

    dCanvas:Connect(oTimer:GetId(), wx.wxEVT_TIMER, tick);
    return {request=request, options=options, poses=function() return tPreview; end, begin = begin, move = move, release = release, reset = reset, state = state};
end

return Throws;
