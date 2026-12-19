--[[!
@fqxn CFS.Architect.DicePhysics
@desc Shared simulation in table units and seconds. Material response and rotation never draw random numbers.
!]]
local DieMaterial = require("Architect.DieMaterial");
local DicePhysics = {};

--[[!
@fqxn CFS.Architect.DicePhysics.orientation
@desc Returns a row-major rotation with the same yaw and pitch as a resting mesh.
!]]
function DicePhysics.orientation(a, b)
    local ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b);
    return {ca,0,sa, sb*sa,cb,-sb*ca, -cb*sa,sb,cb*ca};
end

--[[!
@fqxn CFS.Architect.DicePhysics.turn
@desc Rotates the local axes by a world-space rotation vector in radians.
!]]
local function turn(t, x, y, z)
    local a = math.sqrt(x*x+y*y+z*z);
    if (a < 1e-12) then return; end
    local c, s = math.cos(a), math.sin(a);
    x, y, z = x/a, y/a, z/a;
    for j = 1, 3 do
        local u, v, w = t[j], t[j+3], t[j+6];
        local k = (x*u+y*v+z*w)*(1-c);
        t[j] = u*c+(y*w-z*v)*s+x*k;
        t[j+3] = v*c+(z*u-x*w)*s+y*k;
        t[j+6] = w*c+(x*v-y*u)*s+z*k;
    end
end

--[[!
@fqxn CFS.Architect.DicePhysics.prepare
@desc Captures the mass, rolling radius and surface response for one body.
!]]
function DicePhysics.prepare(s, sName, nSides, tMesh)
    local t = DieMaterial.physics(sName);
    s.surface, s.mass, s.radius = t, t.density*s.size^3, 0.44*s.size;
    s.resistance = t.resistance*(0.54+math.min(1, 6/nSides));
    s.wx, s.wy, s.spin = 0, 0, 0;
    s.mesh = tMesh or require("Windows.Architect.DieMesh").get(nSides);
    s.unit = 0.48*s.size/s.mesh.radius;
    s.rotation = s.rotation or DicePhysics.orientation(0,0);
    s.quiet, s.slideTime = 0, 0;
    s.z = s.unit+(s.height or 0);
    s.rest = false;
end

--[[!
@fqxn CFS.Architect.DicePhysics.wall
@desc Reflects the normal component and applies limited sliding friction at the contact point.
!]]
local function wall(s, x, y)
    local v = s.vx*x+s.vy*y;
    if (v >= 0) then return; end
    local n = -(1.24+0.60*s.surface.bounce)*v;
    local slip = s.vy*x-s.vx*y-s.radius*s.spin;
    local limit = n*s.surface.grip*0.4;
    local f = math.max(-limit, math.min(limit, -slip/3.5));
    s.vx, s.vy = s.vx+n*x-f*y, s.vy+n*y+f*x;
    s.spin = s.spin-2.5*f/s.radius;
end

--[[!
@fqxn CFS.Architect.DicePhysics.constrain
@desc Resolves both boundary normals at corners and clamps the footprint to its zone.
!]]
local function constrain(s)
    if (s.maxX <= 0) then s.vx = 0;
    elseif (s.x <= 0) then wall(s,1,0);
    elseif (s.x >= s.maxX) then wall(s,-1,0); end
    if (s.maxY <= 0) then s.vy = 0;
    elseif (s.y <= 0) then wall(s,0,1);
    elseif (s.y >= s.maxY) then wall(s,0,-1); end
    s.x = math.max(0, math.min(s.maxX, s.x));
    s.y = math.max(0, math.min(s.maxY, s.y));
end

--[[!
@fqxn CFS.Architect.DicePhysics.contact
@desc Resolves overlapping round envelopes with a mass-weighted impulse and tangential spin.
!]]
local function contact(a, b)
    local x = b.x + b.w/2 - a.x - a.w/2;
    local y = b.y + b.h/2 - a.y - a.h/2;
    local d = math.sqrt(x*x + y*y);
    local r, z = a.radius+b.radius, a.height-b.height;
    if (d*d+z*z >= r*r) then return; end
    if (d < 0.0001) then x, y = 1, 0; else x, y = x/d, y/d; end
    local u, v = b.mass/(a.mass+b.mass), a.mass/(a.mass+b.mass);
    local push = math.sqrt(r*r-z*z)-d;
    a.x, a.y = a.x-x*push*u, a.y-y*push*u;
    b.x, b.y = b.x+x*push*v, b.y+y*push*v;
    local dx, dy = a.vx-b.vx, a.vy-b.vy;
    local speed = dx*x+dy*y;
    if (speed > 0) then
        a.rest, b.rest = false, false;
        local n = (1.28+0.6*math.sqrt(a.surface.bounce*b.surface.bounce))*speed;
        local slip = dy*x-dx*y+a.spin*a.radius+b.spin*b.radius;
        local limit = n*math.min(a.surface.grip,b.surface.grip);
        local f = math.max(-limit, math.min(limit, slip/3.5));
        local ix, iy = n*x-f*y, n*y+f*x;
        a.vx, a.vy = a.vx-ix*u, a.vy-iy*u;
        b.vx, b.vy = b.vx+ix*v, b.vy+iy*v;
        a.spin, b.spin = a.spin-2.5*f*u/a.radius, b.spin-2.5*f*v/b.radius;
    end
    constrain(a);
    constrain(b);
end

--[[!
@fqxn CFS.Architect.DicePhysics.pickup
@desc Samples an isotropic starting pose and independent hand spin. No face is selected.
!]]
function DicePhysics.pickup(s)
    local a, b = 2*math.pi*math.random(), math.asin(2*math.random()-1);
    s.initial = DicePhysics.orientation(a,b);
    turn(s.initial,0,0,2*math.pi*math.random());
    s.handX, s.handY, s.handZ = 18*math.random()-9, 18*math.random()-9, 10*math.random()-5;
end

--[[!
@fqxn CFS.Architect.DicePhysics.hold
@desc Samples a spinning concealed die at the current elapsed pickup time.
!]]
function DicePhysics.hold(s, t)
    s.shake = math.sin(t*51)*s.size*0.045;
    s.height = (0.15+0.04*math.sin(t*37))*s.size;
    s.rotation = {table.unpack(s.initial)};
    turn(s.rotation,(s.handX+10)*t,(s.handY+9)*t,s.handZ*t);
end

--[[!
@fqxn CFS.Architect.DicePhysics.support
@desc Finds the lowest actual vertex in table coordinates and its moment arm about the center.
!]]
local function support(s)
    local t, v = s.rotation, s.mesh.vertices;
    local a,b,c = t[7],t[8],t[9];
    local low, p = math.huge;
    for i = 1, #v do
        local q = v[i];
        local z = a*q[1]+b*q[2]+c*q[3];
        if (z < low) then low, p = z, q; end
    end
    local k = s.unit;
    return -low*k, k*(t[1]*p[1]+t[2]*p[2]+t[3]*p[3]), k*(t[4]*p[1]+t[5]*p[2]+t[6]*p[3]);
end

--[[!
@fqxn CFS.Architect.DicePhysics.launch
@desc Releases the held solid with the measured lateral velocity and angular momentum.
!]]
function DicePhysics.launch(s)
    local r = math.max(16,s.radius);
    s.vz = math.sqrt(s.vx*s.vx+s.vy*s.vy)*0.32;
    s.wx, s.wy = s.handX-s.vy/r, s.handY+s.vx/r;
    s.spin = s.handZ+(s.vx-s.vy)*0.003;
    s.z = s.height+support(s);
    s.rest = false;
end

--[[!
@fqxn CFS.Architect.DicePhysics.toss
@desc Use the same hand and release model for a preview group or a single reroll.
!]]
function DicePhysics.toss(s)
    s.quiet, s.slideTime, s.height = 0, 0, s.size*0.6;
    DicePhysics.pickup(s);
    DicePhysics.hold(s,0.3+math.random());
    local a = math.random()*2*math.pi;
    s.vx, s.vy = 640*math.cos(a), 640*math.sin(a);
    DicePhysics.launch(s);
end

--[[!
@fqxn CFS.Architect.DicePhysics.result
@desc Reads a stationary solid. The D4 vertex points opposite the supporting face normal.
!]]
function DicePhysics.result(s)
    if (not s.rest) then return nil; end
    local t, k = s.rotation, #s.mesh == 4 and -1 or 1;
    for i, f in ipairs(s.mesh) do
        local v = f.normal;
        if (k*(t[7]*v[1]+t[8]*v[2]+t[9]*v[3]) > 0.999999) then return i; end
    end
end

--[[!
@fqxn CFS.Architect.DicePhysics.sleep
@desc Tips stalled edges under low energy and sleeps only on a nearly flat supporting face.
!]]
local function sleep(s, dt)
    local t = s.rotation;
    local low, v = math.huge;
    for _, f in ipairs(s.mesh) do
        local p = f.normal;
        local z = t[7]*p[1]+t[8]*p[2]+t[9]*p[3];
        if (z < low) then low, v = z, p; end
    end
    local x = t[1]*v[1]+t[2]*v[2]+t[3]*v[3];
    local y = t[4]*v[1]+t[5]*v[2]+t[6]*v[3];
    local d = math.sqrt(x*x+y*y);
    if (low < -0.9998) then
        local k = d > 0 and math.atan(d,-low)/d or 0;
        turn(t,-y*k,x*k,0);
        s.vx, s.vy, s.vz, s.wx, s.wy, s.spin = 0,0,0,0,0,0;
        s.z, s.height, s.rest = s.unit, 0, true;
        return true;
    end
    -- A single support sample can alternate between vertices on a nearly
    -- motionless edge. Tip downhill toward the nearest supporting plane.
    if (s.quiet > 0.08) then
        local k = math.min(1.8, 9*d)*dt/d;
        turn(t,-y*k,x*k,0);
        s.z = support(s);
    end
    return false;
end

--[[!
@fqxn CFS.Architect.DicePhysics.integrate
@desc Applies gravity and contact impulses at the hull support point with an approximate scalar inertia.
!]]
local function integrate(s, dt)
    if (s.rest) then return true; end
    local t = s.surface;
    s.x, s.y = s.x+s.vx*dt, s.y+s.vy*dt;
    s.z = s.z+(s.vz-1225*dt)*dt;
    s.vz = s.vz-2450*dt;
    constrain(s);
    turn(s.rotation,s.wx*dt,s.wy*dt,s.spin*dt);
    local h,x,y = support(s);
    local gap = s.z-h;
    s.height = math.max(0,gap);
    local drag = 0.30;
    if (gap <= 0) then
        s.z = h;
        local inv = 1/(0.4*s.radius*s.radius);
        local closing = -(s.vz+s.wx*y-s.wy*x);
        if (closing > 0) then
            local e = closing > 85 and t.bounce or 0;
            local j = (1+e)*closing/(1+(x*x+y*y)*inv);
            s.vz = s.vz+j;
            s.wx, s.wy = s.wx+y*j*inv, s.wy-x*j*inv;
            local u, v = s.vx-h*s.wy-y*s.spin, s.vy+h*s.wx+x*s.spin;
            local f = math.min(t.grip*j/math.max(1e-9,math.sqrt(u*u+v*v)),1/(1+(h*h+x*x+y*y)*inv));
            s.vx, s.vy = s.vx-u*f, s.vy-v*f;
            s.wx, s.wy = s.wx-h*v*f*inv, s.wy+h*u*f*inv;
            s.spin = s.spin+(y*u-x*v)*f*inv;
        end
        drag = t.drag+s.resistance/math.max(100,math.sqrt(s.vx*s.vx+s.vy*s.vy));
        if (math.abs(s.vz)<45 and s.vx*s.vx+s.vy*s.vy<400 and
            (s.wx*s.wx+s.wy*s.wy+s.spin*s.spin)*s.radius*s.radius<1200) then
            s.quiet = s.quiet+dt;
            if (sleep(s,dt)) then return true; end
        else
            s.quiet = 0;
        end
    end
    local k = math.exp(-drag*dt);
    s.vx,s.vy,s.wx,s.wy,s.spin = s.vx*k,s.vy*k,s.wx*k,s.wy*k,s.spin*k;
    return false;
end

--[[!
@fqxn CFS.Architect.DicePhysics.reach
@desc Projects the outermost corner onto a horizontal separation axis.
!]]
local function reach(s, x, y)
    local t = s.rotation;
    local u, v, w = x*t[1]+y*t[4], x*t[2]+y*t[5], x*t[3]+y*t[6];
    local n = 0;
    for _, p in ipairs(s.mesh.vertices) do
        n = math.max(n,u*p[1]+v*p[2]+w*p[3]);
    end
    return n*s.unit;
end

--[[!
@fqxn CFS.Architect.DicePhysics.slide
@desc Slides a resting pair apart in small steps. A wall transfers the remaining correction to the other die.
!]]
local function slide(a,b,dt)
    local x = b.x+b.w/2-a.x-a.w/2;
    local y = b.y+b.h/2-a.y-a.h/2;
    local d = math.sqrt(x*x+y*y);
    if (d >= 0.48*(a.size+b.size)) then return false; end
    if (d < 1e-8) then
        x, y = 1, 0;
        if (a.maxX+b.maxX < a.maxY+b.maxY) then x, y = 0, 1; end
    else
        x, y = x/d, y/d;
    end
    local gap = reach(a,x,y)+reach(b,-x,-y)-d;
    if (gap < 0.001) then return false; end
    if (dt < 1e-9) then return true; end
    local step = math.min(gap,dt*math.min(a.size,b.size)*1.8);
    local ax, ay, bx, by = a.x,a.y,b.x,b.y;
    local u = step*b.mass/(a.mass+b.mass);
    a.x, a.y = ax-u*x, ay-u*y;
    constrain(a);
    local v = step-(ax-a.x)*x-(ay-a.y)*y;
    b.x, b.y = bx+v*x, by+v*y;
    constrain(b);
    local extra = v-(b.x-bx)*x-(b.y-by)*y;
    a.x, a.y = a.x-extra*x, a.y-extra*y;
    constrain(a);
    return (ax-a.x+b.x-bx)*x+(ay-a.y+b.y-by)*y > 1e-6;
end

--[[!
@fqxn CFS.Architect.DicePhysics.advance
@desc Advances the group in bounded steps and reports when every body is at rest.
!]]
function DicePhysics.advance(tBodies, nSeconds)
    local nStep, bRest = 1/240, false;
    for _, s in ipairs(tBodies) do
        if (not s.surface) then DicePhysics.prepare(s,"Plain",6); end
        nStep = math.min(nStep, math.max(1/1800, s.size/7200));
    end
    while (nSeconds > 0) do
        local dt = math.min(nStep,nSeconds);
        nSeconds = nSeconds-dt;
        bRest = true;
        for _, s in ipairs(tBodies) do
            if (not integrate(s,dt)) then bRest = false; end
        end
        for i, a in ipairs(tBodies) do
            for j = i+1, #tBodies do
                local b = tBodies[j];
                if (a.rest and b.rest) then
                    -- Bound the correction in crowded zones with no room to separate.
                    if (a.slideTime < 1 and slide(a,b,dt)) then
                        a.slideTime = a.slideTime+dt;
                        bRest = false;
                    end
                else
                    contact(a,b);
                end
            end
            if (not a.rest) then bRest = false; end
        end
    end
    return bRest;
end

return DicePhysics;
