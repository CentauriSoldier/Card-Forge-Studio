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
        if (tFlying or tHeld) then return; end
        local oDie = tItem.die;
        local oParent = tItem.zone.getParentZone();
        local r = oParent.getBounds();
        tBodies = {};
        for _, oZone in ipairs(oParent.getChildZones()) do
            local oOther = tDice[oZone];
            if (oOther) then
                local t = oZone.getBounds();
                local f = Mesh.get(oOther.getSides())[oOther.getFace()];
                local v = tPreview[oOther] or {x = t[1], y = t[2]};
                v.die, v.maxX, v.maxY = oOther, r[3] - t[3], r[4] - t[4];
                v.w, v.h, v.size = t[3], t[4], math.min(t[3], t[4]);
                v.yaw, v.pitch = f.yaw, f.pitch;
                v.rotation = v.rotation or Physics.orientation(f.yaw,f.pitch);
                Physics.prepare(v,oOther.getMaterial(),oOther.getSides(),Mesh.get(oOther.getSides()));
                v.rest = true;
                v.vx, v.vy, v.vz, v.height, v.spin = 0, 0, 0, 0, 0;
                tPreview[oOther] = v;
                tBodies[#tBodies+1] = v;
            end
        end
        local s = tPreview[oDie];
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
            oTimer:Stop();
            s.rotation, s.height = s.restRotation, 0;
            fStatus("Throw cancelled.");
            s.x, s.y = s.startX, s.startY;
            dCanvas:Refresh(false);
            return;
        end
        local nNow = oClock:Time();
        local nSpeed = math.sqrt(s.vx*s.vx + s.vy*s.vy);
        local nFactor = math.min(1, 1800/math.max(1, nSpeed)) * math.exp(-(nNow-s.last)/100);
        s.vx, s.vy = s.vx*nFactor, s.vy*nFactor;
        Physics.launch(s);
        s.last = nNow;
        tFlying = s;
        fStatus("Rolling "..s.die.getName().."...");
        oTimer:Start(16);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.tick
    @desc Refreshes pickup and advances all bodies until the physical simulation reports rest.
    !]]
    local function tick()
        if (tHeld) then
            shake(tHeld);
            dCanvas:Refresh(false);
            return;
        end
        local s = tFlying;
        if (not s) then return; end
        local nNow = oClock:Time();
        local dt = math.min(0.1,(nNow-s.last)/1000);
        s.last = nNow;
        if (Physics.advance(tBodies,dt)) then
            oTimer:Stop();
            tFlying = nil;
            for _, v in ipairs(tBodies) do
                local nFace = Physics.result(v);
                if (nFace) then v.die.recordLanding(nFace); end
            end
            fStatus(s.die.getName().." rolled "..s.die.getFace());
        end
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Throws.reset
    @desc Stops timers and clears transient positions on leaving preview.
    !]]
    local function reset()
        release(true);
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
    return {begin = begin, move = move, release = release, reset = reset, state = state};
end

return Throws;
