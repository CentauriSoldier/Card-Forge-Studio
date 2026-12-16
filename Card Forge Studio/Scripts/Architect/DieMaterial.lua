--[[!
@fqxn CFS.Architect.DieMaterial
@desc Shared die finish definitions. Surface details use face coordinates and never consume gameplay randomness.
!]]
local DieMaterial = {names = {"Plain", "Metal", "Wood", "Bone", "Rusted Metal", "Plastic",
    "Resin", "Ceramic", "Stone", "Marble", "Rubber", "Brushed Metal"}};

--[[!
@fqxn CFS.Architect.DieMaterial.valid
@desc Checks a serialized material name against the editor choices.
!]]
function DieMaterial.valid(sName)
    for _, s in ipairs(DieMaterial.names) do
        if (sName == s) then return true; end
    end
    return false;
end

--[[!
@fqxn CFS.Architect.DieMaterial.color
@desc Shades the user's tint with diffuse light, finish highlights and the optional result highlight.
!]]
function DieMaterial.color(sName, r, g, b, nLight, nGold, nTone)
    local nShade = 0.35 + 0.65*nLight;
    local nWhite = 0;
    if (sName == "Rusted Metal" and nTone < 0) then
        local k = -nTone;
        r, g, b = 125*k+0.12*r, 51*k+0.09*g, 19*k+0.07*b;
    elseif (sName == "Brushed Metal") then
        nShade = 0.43+0.46*nLight;
        nWhite = nTone*(0.24+0.42*nLight);
    elseif (sName == "Plastic") then
        nShade = 0.42+0.58*nLight;
        nWhite = nTone*(0.22+0.47*nLight);
    elseif (sName == "Resin") then
        nShade = 0.31+0.58*nLight;
        nWhite = nTone*(0.38+0.42*nLight);
    elseif (sName == "Ceramic") then
        nShade = 0.52+0.48*nLight;
        nWhite = 0.12+nTone*(0.18+0.48*nLight);
    elseif (sName == "Stone") then
        nShade = (0.45+0.48*nLight)*nTone;
        nWhite = 0.08;
    elseif (sName == "Marble") then
        nShade = (0.43+0.53*nLight)*nTone;
        nWhite = 0.15*nTone;
    elseif (sName == "Rubber") then
        nShade = (0.30+0.42*math.sqrt(nLight))*nTone;
        nWhite = 0.025;
    elseif (sName == "Metal" or sName == "Rusted Metal") then
        nShade = (0.36 + 0.58*nLight)*(0.55 + nTone*0.8);
        nWhite = nTone^3*(0.45+0.5*nLight);
    elseif (sName == "Wood") then
        nShade = nShade*nTone;
        g, b = g*0.91, b*0.78;
    elseif (sName == "Bone") then
        nWhite = 0.22;
        nShade = nShade*nTone;
        r, g, b = r*0.68+81, g*0.68+72, b*0.68+55;
    end
    local k = nShade*(1-nWhite)*(1-nGold);
    local h = 255*nWhite*(1-nGold);
    return string.format("#%02X%02X%02X", math.floor(math.min(255,r*k+h+246*nGold)),
        math.floor(math.min(255,g*k+h+153*nGold)), math.floor(math.min(255,b*k+h+29*nGold)));
end

--[[!
@fqxn CFS.Architect.DieMaterial.reflection
@desc Returns reflection bands along the projected facet, shifted by its world normal.
!]]
function DieMaterial.reflection(x, y, sName)
    local p = 0.41+0.15*x-0.12*y;
    if (sName == "Plastic") then
        return {{0,0.24},{p-0.12,0.07},{p,0.51},{p+0.06,0.09},{1,0}};
    elseif (sName == "Resin") then
        return {{0,0.68},{0.14,0.18},{p,0.03},{0.73,0.23},{0.90,0.57},{1,0.15}};
    elseif (sName == "Ceramic") then
        return {{0,0.26},{p-0.07,0.10},{p,0.97},{p+0.035,0.19},{1,0.03}};
    elseif (sName == "Brushed Metal") then
        local t = {};
        for j = 0, 48 do
            local f = j/48;
            t[j+1] = {f, 0.13+0.66*math.exp(-25*(f-p)^2)+0.11*math.sin(j*2.7)};
        end
        return t;
    elseif (sName ~= "Metal" and sName ~= "Rusted Metal") then
        return nil;
    end
    return {{0,0.19},{p-0.19,0.47},{p-0.05,0.84},{p,1},{p+0.09,0.55},
        {p+0.17,0.14},{0.86,0.4},{1,0.73}};
end

local tCache = setmetatable({}, {__mode = "k"});

--[[!
@fqxn CFS.Architect.DieMaterial.details
@desc Caches grain ribbons and pores inside a convex face. Each ribbon follows the cross section between its lower and upper edges.
!]]
function DieMaterial.details(tFace, i, sName)
    local tEntry = tCache[tFace] or {};
    tCache[tFace] = tEntry;
    if (tEntry[sName]) then return tEntry[sName]; end
    local tDetail = {};
    tEntry[sName] = tDetail;
    local tPoints, nMin, nMax = {}, math.huge, -math.huge;
    local a = 0.24 + 0.32*math.sin(i*4);
    local ca, sa = math.cos(a), math.sin(a);
    for j, v in ipairs(tFace) do
        local u, w = 0, 0;
        for k = 1, 3 do
            local d = v[k]-tFace.center[k];
            u, w = u+d*tFace.u[k], w+d*tFace.w[k];
        end
        local x = ca*u + sa*w;
        tPoints[j] = {x, ca*w-sa*u};
        nMin, nMax = math.min(nMin,x), math.max(nMax,x);
    end
    local bWood = sName == "Wood";
    local bRust, bMarble = sName == "Rusted Metal", sName == "Marble";
    local nSteps = bWood and 22 or bMarble and 32 or bRust and 13 or 5;
    local nCount = bWood and 17 or bMarble and 7 or bRust and 22 or sName == "Bone" and 32 or 56;
    for j = 1, nCount do
        local nPhase = j*2.39996 + i*0.57;
        local tBand = {tone = j%3 == 0 and 1.18 or (bWood and 0.70 or 0.81)};
        tDetail[j] = tBand;
        local nStart = bWood and 0.003 or 0.04+0.89*(math.sin(nPhase*9.7)*473.1%1);
        local nSpan = bWood and 0.994 or 0.009+0.028*(math.cos(nPhase)*417.7%1);
        if (bRust) then
            nSpan = 0.05+0.43*(math.sin(nPhase*2.1)*123.7%1)^2;
            nStart = (1-nSpan)*(math.sin(nPhase*9.7)*473.1%1);
            tBand.tone = j%3 == 0 and -1.48 or j%2 == 0 and -0.72 or -1.1;
        elseif (bMarble) then
            nStart, nSpan = 0.001, 0.998;
            tBand.tone = j%2 == 0 and 1.28 or 0.63;
        elseif (sName == "Stone") then
            nSpan = nSpan*1.7;
            tBand.tone = j%3 == 0 and 1.36 or 0.59;
        elseif (sName == "Rubber") then
            nSpan = nSpan*0.54;
            tBand.tone = j%2 == 0 and 1.1 or 0.88;
        end
        for m = 0, nSteps do
            local f = m/nSteps;
            local x = nMin + (nMax-nMin)*(nStart+nSpan*f);
            local nLow, nHigh = math.huge, -math.huge;
            local p = tPoints[#tPoints];
            for _, q in ipairs(tPoints) do
                if ((q[1] > x) ~= (p[1] > x)) then
                    local y = p[2]+(q[2]-p[2])*(x-p[1])/(q[1]-p[1]);
                    nLow, nHigh = math.min(nLow,y), math.max(nHigh,y);
                end
                p = q;
            end
            local t = bWood and (j+0.27*math.sin(nPhase)+0.37*math.sin(8*f+j*0.4+i)+0.12*math.sin(17*f+nPhase))/18
                or 0.06+0.88*(math.sin(nPhase)*401.5%1);
            local h = bWood and 0.004+0.008*(0.5+0.5*math.sin(11*f+nPhase)) or 0.008*math.sin(math.pi*f);
            if (bRust) then
                t = 0.15+0.7*(math.sin(nPhase)*401.5%1)+0.025*math.sin(18*f+nPhase);
                h = nSpan*(0.21+0.07*math.sin(nPhase+26*f)+0.05*math.sin(39*f))*math.sin(math.pi*f);
            elseif (bMarble) then
                t = (j+0.52*math.sin(6*f+i+j)+0.19*math.sin(17*f+nPhase)+0.08*math.sin(54*f+i))/8;
                h = 0.003+0.013*math.sin(nPhase+8*f)^4;
            elseif (sName == "Stone") then
                h = h*2.1;
            end
            for _, nSign in ipairs({-1,1}) do
                local y = nLow + (nHigh-nLow)*(t+nSign*h);
                local u, w = ca*x-sa*y, sa*x+ca*y;
                local v = {};
                for k = 1, 3 do v[k] = tFace.center[k]+u*tFace.u[k]+w*tFace.w[k]; end
                tBand[nSign == 1 and m+1 or 2*nSteps+2-m] = v;
            end
        end
    end
    return tDetail;
end

-- Tabletop tuning values, not laboratory measurements. Density is relative
-- to plastic. Drag is per second and resistance is in table units per second squared.
local _tPhysical = {
    Plain =           {bounce=0.40, grip=0.51, drag=2.5, resistance=410, density=1.10},
    Metal =           {bounce=0.26, grip=0.32, drag=1.9, resistance=510, density=7.20},
    Wood =            {bounce=0.36, grip=0.60, drag=2.9, resistance=465, density=0.72},
    Bone =            {bounce=0.32, grip=0.52, drag=2.6, resistance=445, density=1.80},
    ["Rusted Metal"] ={bounce=0.20, grip=0.68, drag=3.1, resistance=620, density=7.20},
    Plastic =         {bounce=0.46, grip=0.43, drag=2.3, resistance=365, density=1.00},
    Resin =           {bounce=0.42, grip=0.45, drag=2.4, resistance=390, density=1.20},
    Ceramic =         {bounce=0.35, grip=0.33, drag=2.1, resistance=420, density=2.35},
    Stone =           {bounce=0.18, grip=0.64, drag=3.0, resistance=580, density=2.70},
    Marble =          {bounce=0.29, grip=0.29, drag=1.8, resistance=405, density=2.70},
    Rubber =          {bounce=0.67, grip=0.89, drag=4.3, resistance=790, density=1.15},
    ["Brushed Metal"] = {bounce=0.24, grip=0.42, drag=2.2, resistance=535, density=7.20},
};

--[[!
@fqxn CFS.Architect.DieMaterial.physics
@desc Copies the material response for a throw so simulation state cannot modify the presets.
!]]
function DieMaterial.physics(sName)
    local t = {};
    for k, v in pairs(assert(_tPhysical[sName], "Unknown die finish.")) do t[k] = v; end
    return t;
end

return DieMaterial;
