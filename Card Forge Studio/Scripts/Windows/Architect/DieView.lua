--[[!
@fqxn CFS.Windows.Architect.DieView
@desc Projects a convex die into the native canvas. Each face carries its own marking through the same rotation as the solid.
!]]
local wx = require("wx");
local Mesh = require("Windows.Architect.DieMesh");
local DieMaterial = require("Architect.DieMaterial");
local DieView = {};

-- Digit outlines in a 6 by 10 cell. Inner contours use even-odd filling.
local _tDigits = {
    ["0"] = {{0,2,1,0.5,2.2,0,3.8,0,5,0.5,6,2,6,8,5,9.5,3.8,10,2.2,10,1,9.5,0,8},
        {1.6,2.5,2.1,1.7,3,1.5,3.9,1.7,4.4,2.5,4.4,7.5,3.9,8.3,3,8.5,2.1,8.3,1.6,7.5}},
    ["1"] = {{0.6,2,3,0,4,0,4,8.5,5.8,8.5,5.8,10,0.2,10,0.2,8.5,2.4,8.5,2.4,2.4,1.3,3.2}},
    ["2"] = {{0,2.6,0.5,1,2,0,4,0,5.5,1,6,2.5,5.7,4,2,8.5,6,8.5,6,10,0,10,0,8.4,4.2,3.4,4.3,2.2,3.5,1.5,2.4,1.5,1.7,2,1.5,3}},
    ["3"] = {{0,1.4,1.6,0,4.3,0,5.8,1.4,5.8,3.7,4.6,4.8,6,6,6,8.3,4.3,10,1.5,10,0,8.5,1,7.4,2.2,8.5,3.6,8.5,4.4,7.7,4.4,6.6,3.5,5.7,1.8,5.7,1.8,4.2,3.4,4.2,4.2,3.3,4.2,2.2,3.5,1.5,2.2,1.5,1,2.5}},
    ["4"] = {{0,6.2,3.3,0,5.2,0,5.2,6.2,6,6.2,6,7.7,5.2,7.7,5.2,10,3.6,10,3.6,7.7,0,7.7},{1.6,6.2,3.6,2.5,3.6,6.2}},
    ["5"] = {{0.5,0,5.7,0,5.7,1.5,2,1.5,1.8,4,4.4,4,6,5.6,6,8.3,4.3,10,1.4,10,0,8.5,1,7.4,2.1,8.5,3.6,8.5,4.4,7.7,4.4,6.3,3.6,5.5,0.2,5.5}},
    ["6"] = {{6,1.2,4.6,0,2,0,0.5,1.5,0,4,0,8,1.6,10,4.4,10,6,8.4,6,5.4,4.4,4,2.6,4,1.6,4.6,2,2.4,2.8,1.5,4,1.5,5,2.4},{1.6,6.2,2.4,5.5,3.7,5.5,4.4,6.2,4.4,7.7,3.6,8.5,2.4,8.5,1.6,7.7}},
    ["7"] = {{0,0,6,0,6,1.6,2.6,10,0.8,10,4.3,1.5,0,1.5}},
    ["8"] = {{0,1.6,1.6,0,4.4,0,6,1.6,6,3.7,4.8,4.9,6,6.1,6,8.4,4.4,10,1.6,10,0,8.4,0,6.1,1.2,4.9,0,3.7},
        {1.6,2.2,2.3,1.5,3.7,1.5,4.4,2.2,4.4,3.5,3.7,4.2,2.3,4.2,1.6,3.5},
        {1.6,6.4,2.3,5.7,3.7,5.7,4.4,6.4,4.4,7.8,3.7,8.5,2.3,8.5,1.6,7.8}},
};

--[[!
@fqxn CFS.Windows.Architect.DieView.mark
@desc Projects each outline from the face plane, with a baseline under ambiguous digits.
!]]
local function mark(oGC, fProject, nValue, nRadius, tCenter, tRight, tDown)
    local sText = tostring(nValue);
    local bLine = nValue == 6 or nValue == 9;
    local nWidth = 8*#sText - 2;
    local nHeight = bLine and 12.5 or 10;
    local nScale = 1.84*nRadius/math.sqrt(nWidth*nWidth+nHeight*nHeight);
    local oPath = oGC:CreatePath();
    --[[!
    @fqxn CFS.Windows.Architect.DieView.contour
    @desc Maps one closed glyph contour to the same perspective as the face vertices.
    !]]
    local function contour(tPoints, nOffset, bInvert)
        for k = 1, #tPoints, 2 do
            local x, y = tPoints[k], tPoints[k+1];
            if (bInvert) then x, y = 6-x, 10-y; end
            x, y = (x+nOffset-nWidth/2)*nScale, (y-nHeight/2)*nScale;
            local u, v = fProject(tCenter[1]+x*tRight[1]+y*tDown[1],
                tCenter[2]+x*tRight[2]+y*tDown[2], tCenter[3]+x*tRight[3]+y*tDown[3]);
            if (k == 1) then oPath:MoveToPoint(u,v); else oPath:AddLineToPoint(u,v); end
        end
        oPath:CloseSubpath();
    end
    for j = 1, #sText do
        local s = sText:sub(j,j);
        for _, t in ipairs(_tDigits[s == "9" and "6" or s]) do
            contour(t, (j-1)*8, s == "9");
        end
    end
    if (bLine) then contour({0,11.3,6,11.3,6,12.5,0,12.5}, 0, false); end
    oGC:DrawPath(oPath);
    oPath:delete();
end

--[[!
@fqxn CFS.Windows.Architect.DieView.draw
@desc Renders a shadow, lit faces, shared edges and oriented numbers or pips. Angles are in radians.
!]]
function DieView.draw(oDC, oDie, nX, nY, nSize, tMotion, tCamera)
    local nSides = oDie.getSides();
    local tMesh = Mesh.get(nSides);
    local nResult = oDie.getFace();
    local tEnd = tMesh[nResult];
    local bHeld = tMotion and tMotion.held;
    local sMaterial = oDie.getMaterial();
    local sBody, sMark = oDie.getColors();
    local tMarks = oDie.getMarkOverrides();
    local nRed, nGreen, nBlue = tonumber(sBody:sub(2,3),16), tonumber(sBody:sub(4,5),16), tonumber(sBody:sub(6,7),16);
    if (bHeld) then nX = nX + tMotion.shake*nSize/tMotion.size; end
    local a = tMotion and tMotion.yaw or tEnd.yaw;
    local b = tMotion and tMotion.pitch or tEnd.pitch;
    local nLift = tMotion and tMotion.lift or 0;
    local ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b);
    local nDistance = tCamera.height;
    local nDX, nDY = nX - tCamera.x, nY - tCamera.y;
    local nDepth;
    local nRadius = nSize * 0.48 / tMesh.radius;
    local oGC = wx.wxGraphicsContext.Create(oDC);

    --[[!
    @fqxn CFS.Windows.Architect.DieView.rotate
    @desc Rotates in table space so the resting face stays parallel to the tabletop.
    !]]
    local function rotate(v)
        local t = tMotion and tMotion.rotation;
        if (t) then
            return t[1]*v[1]+t[2]*v[2]+t[3]*v[3],
                t[4]*v[1]+t[5]*v[2]+t[6]*v[3],
                t[7]*v[1]+t[8]*v[2]+t[9]*v[3];
        end
        local x, z = ca*v[1]+sa*v[3], ca*v[3]-sa*v[1];
        local y = cb*v[2] - sb*z;
        z = sb*v[2] + cb*z;
        return x, y, z;
    end

    --[[!
    @fqxn CFS.Windows.Architect.DieView.project
    @desc Projects a rotated point through the camera above the table center.
    !]]
    local function project(x, y, z)
        local k = nDistance / (nDepth - nRadius*z);
        return tCamera.x + (nDX+nRadius*x)*k, tCamera.y + (nDY+nRadius*y)*k, k;
    end

    --[[!
    @fqxn CFS.Windows.Architect.DieView.fill
    @desc Sets the solid surface color.
    !]]
    local function fill(sColor)
        local oBrush = wx.wxBrush(wx.wxColour(sColor));
        oGC:SetBrush(oBrush);
        oBrush:delete();
    end

    oGC:SetPen(wx.wxTRANSPARENT_PEN);
    fill("#111A27");
    -- Project the solid onto the table along the light direction.
    local tShadow = {};
    local nBottom = math.huge;
    for _, tFace in ipairs(tMesh) do
        for _, v in ipairs(tFace) do
            local x, y, z = rotate(v);
            nBottom = math.min(nBottom, z);
            tShadow[#tShadow+1] = {x+0.24*z, y+0.34*z};
        end
    end
    --[[!
    @fqxn CFS.Windows.Architect.DieView.byPosition
    @desc Orders light projections for the convex shadow boundary.
    !]]
    local function byPosition(a, b)
        return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]);
    end
    table.sort(tShadow, byPosition);
    local tHull = {};
    for _, nStep in ipairs({1,-1}) do
        local nStart = #tHull;
        for j = nStep == 1 and 1 or #tShadow, nStep == 1 and #tShadow or 1, nStep do
            local c = tShadow[j];
            while (#tHull >= nStart+2) do
                local a, b = tHull[#tHull-1], tHull[#tHull];
                if ((b[1]-a[1])*(c[2]-a[2]) - (b[2]-a[2])*(c[1]-a[1]) > 1e-12) then break; end
                tHull[#tHull] = nil;
            end
            tHull[#tHull+1] = c;
        end
        tHull[#tHull] = nil;
    end
    local nHeight = nLift - nBottom*nRadius;
    nDepth = nDistance - math.min(nHeight, nDistance*0.75);
    local oShadow = oGC:CreatePath();
    for j, v in ipairs(tHull) do
        local x, y = nX+nRadius*v[1]+0.24*nHeight, nY+nRadius*v[2]+0.34*nHeight;
        if (j == 1) then oShadow:MoveToPoint(x,y); else oShadow:AddLineToPoint(x,y); end
    end
    oShadow:CloseSubpath();
    oGC:DrawPath(oShadow);
    oShadow:delete();
    local oEdge = wx.wxPen(wx.wxColour("#93DEDF"), 1, wx.wxPENSTYLE_SOLID);
    for i, tFace in ipairs(tMesh) do
        local x, y, z = rotate(tFace.normal);
        local nFacing = (z*nDepth - x*nDX - y*nDY - nRadius)/nDistance;
        if (nFacing > 0.0001) then
            local oPath = oGC:CreatePath();
            for j, v in ipairs(tFace) do
                local u, w = project(rotate(v));
                if (j == 1) then
                    oPath:MoveToPoint(u, w);
                else
                    oPath:AddLineToPoint(u, w);
                end
            end
            oPath:CloseSubpath();
            local nLight = math.max(0, 0.72*z - 0.38*x - 0.54*y);
            local nGold = not bHeld and (not tMotion or tMotion.rest) and i == nResult and z > 0.85 and 0.42 or 0;
            --[[!
            @fqxn CFS.Windows.Architect.DieView.surface
            @desc Combines this facet's light and result tint with a material sample.
            !]]
            local function surface(nTone)
                return DieMaterial.color(sMaterial, nRed, nGreen, nBlue, nLight, nGold, nTone);
            end
            local tBands = DieMaterial.reflection(x,y,sMaterial);
            if (tBands) then
                local oStops = wx.wxGraphicsGradientStops(wx.wxColour(surface(tBands[1][2])),
                    wx.wxColour(surface(tBands[#tBands][2])));
                for j = 2, #tBands-1 do
                    oStops:Add(wx.wxColour(surface(tBands[j][2])), tBands[j][1]);
                end
                local px, py = project(rotate(tFace.center));
                local r = tFace.inset*nRadius;
                local oBrush = oGC:CreateLinearGradientBrush(px-r*0.52,py-r,px+r*0.52,py+r,oStops);
                oGC:SetBrush(oBrush);
                oBrush:delete();
                oStops:delete();
            else
                fill(surface(1));
            end
            oGC:SetPen(oEdge);
            oGC:DrawPath(oPath);
            if ((sMaterial == "Rusted Metal" or (not tBands and sMaterial ~= "Plain")) and nFacing*nRadius*tFace.inset > 4) then
                oGC:SetPen(wx.wxTRANSPARENT_PEN);
                local nPixels = nFacing*nRadius*tFace.inset;
                local nStride = nPixels < 16 and 4 or nPixels < 32 and 2 or 1;
                if (sMaterial == "Marble" or sMaterial == "Rusted Metal") then nStride = math.min(2,nStride); end
                local tPaths = {};
                for k, tBand in ipairs(DieMaterial.details(tFace,i,sMaterial)) do
                    if (k%nStride == 0) then
                        local oBand = tPaths[tBand.tone] or oGC:CreatePath();
                        tPaths[tBand.tone] = oBand;
                        for j, v in ipairs(tBand) do
                            local m = math.min(j,#tBand+1-j);
                            if (m == #tBand/2 or (m-1)%nStride == 0) then
                                local px, py = project(rotate(v));
                                if (j == 1) then oBand:MoveToPoint(px,py); else oBand:AddLineToPoint(px,py); end
                            end
                        end
                        oBand:CloseSubpath();
                    end
                end
                for nTone, oBand in pairs(tPaths) do
                    fill(surface(nTone));
                    oGC:DrawPath(oBand);
                    oBand:delete();
                end
            end
            oPath:delete();

            if (not bHeld and nFacing > 0.0001) then
                oGC:SetPen(wx.wxTRANSPARENT_PEN);
                if (nSides ~= 4) then fill(tMarks[i] or sMark); end
                if (nSides == 4) then
                    for j, tOpposite in ipairs(tMesh) do
                        if (j ~= i) then
                            -- The corner opposite face j is -3 times its normal.
                            fill(tMarks[j] or sMark);
                            local u, v, d = rotate(tOpposite.normal);
                            local k = math.sqrt(8);
                            local tDown = {(x+3*u)/k, (y+3*v)/k, (z+3*d)/k};
                            local tRight = {tDown[2]*z-tDown[3]*y, tDown[3]*x-tDown[1]*z, tDown[1]*y-tDown[2]*x};
                            local tCenter = {0.44*x-1.68*u, 0.44*y-1.68*v, 0.44*z-1.68*d};
                            mark(oGC, project, j, 0.44*tFace.inset, tCenter, tRight, tDown);
                        end
                    end
                elseif (nSides == 6) then
                    local r = tFace.inset;
                    local u, v, du = rotate(tFace.u);
                    local w, h, dw = rotate(tFace.w);
                    for j = -1, 1 do
                        for k = -1, 1 do
                            local bCenter = j == 0 and k == 0 and i % 2 == 1;
                            local bCorner = j*k == 1 and i >= 2 or j*k == -1 and i >= 4;
                            if (bCenter or bCorner or (i == 6 and j ~= 0 and k == 0)) then
                                local d = r * (i == 1 and 0.24 or 0.15);
                                local oPip = oGC:CreatePath();
                                for m = 0, 31 do
                                    local a = m*math.pi/16;
                                    local s, t = j*r*0.53+d*math.cos(a), k*r*0.53+d*math.sin(a);
                                    local px, py = project(x+s*u+t*w, y+s*v+t*h, z+s*du+t*dw);
                                    if (m == 0) then oPip:MoveToPoint(px,py); else oPip:AddLineToPoint(px,py); end
                                end
                                oPip:CloseSubpath();
                                oGC:DrawPath(oPip);
                                oPip:delete();
                            end
                        end
                    end
                else
                    mark(oGC, project, i, tFace.inset, {rotate(tFace.center)}, {rotate(tFace.u)}, {rotate(tFace.w)});
                end
            end
        end
    end
    oGC:delete();
    oEdge:delete();
end

return DieView;
