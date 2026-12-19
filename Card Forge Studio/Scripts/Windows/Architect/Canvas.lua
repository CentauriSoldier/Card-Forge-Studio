--[[!
@fqxn CFS.Windows.Architect.Canvas
@desc Fits the table to the workspace. Nested objects can be selected, moved and resized in parent coordinates.
!]]
local wx = require("wx");
local DieView = require("Windows.Architect.DieView");
local Throws = require("Windows.Architect.Throws");
local Canvas = {};

--[[!
@fqxn CFS.Windows.Architect.Canvas.create
@desc Builds the editor surface for a root zone with selection and geometry callbacks.
!]]
function Canvas.create(dParent, oRoot, fSelect, fChanged, tKinds, tGrid, tDice, fStatus, tLayout)
    tKinds = tKinds or {};
    local dCanvas = wx.wxScrolledWindow(dParent, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxDefaultSize,
        wx.wxHSCROLL + wx.wxVSCROLL);
    dCanvas:SetScrollRate(1, 1);
    dCanvas:EnableScrolling(false, false);
    dCanvas:SetBackgroundStyle(wx.wxBG_STYLE_PAINT);
    local tRollDice = {};
    local tThrows = Throws.create(dCanvas, fStatus, tRollDice);
    local bRolling = false;
    local oSelected, bGrid, tDrag = oRoot, true, nil;
    local bSnap, nSpacing = false, 40;
    local tRects, tSelection = {}, nil;
    local nScale, nZoom = 1, 1;
    local nLeft, nTop = 0, 0;
    local bSizing = false;

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.viewport
    @desc Computes fit from the outer size so native scrollbars never feed back into zoom. Centers each axis that fits.
    !]]
    local function viewport()
        if (bSizing) then return; end
        bSizing = true;
        local t = oRoot.getBounds();
        local oSize = dCanvas:GetSize();
        local nFit = math.min(math.max(1, oSize:GetWidth() - 80) / t[3], math.max(1, oSize:GetHeight() - 96) / t[4]);
        nScale = nFit * nZoom;
        local nWidth, nHeight = math.ceil(t[3] * nScale) + 80, math.ceil(t[4] * nScale) + 96;
        dCanvas:SetVirtualSize(nWidth, nHeight);
        local oClient = dCanvas:GetClientSize();
        nLeft = math.floor((math.max(nWidth, oClient:GetWidth()) - t[3] * nScale) / 2);
        nTop = math.floor((math.max(nHeight, oClient:GetHeight()) - t[4] * nScale) / 2);
        bSizing = false;
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.zoom
    @desc Zooms around the pointer or viewport center. Zero restores the fitted view.
    !]]
    local function zoom(nSteps, nX, nY)
        if (tDrag) then return; end
        local oClient = dCanvas:GetClientSize();
        nX, nY = nX or oClient:GetWidth() / 2, nY or oClient:GetHeight() / 2;
        local nScrollX, nScrollY = dCanvas:GetViewStart();
        local nAnchorX = (nX + nScrollX - nLeft) / nScale;
        local nAnchorY = (nY + nScrollY - nTop) / nScale;
        nZoom = nSteps == 0 and 1 or math.max(0.25, math.min(32, nZoom * (1 + tGrid.zoomRate / 100) ^ nSteps));
        viewport();
        dCanvas:Scroll(math.max(0, math.floor(nLeft + nAnchorX * nScale - nX + 0.5)),
            math.max(0, math.floor(nTop + nAnchorY * nScale - nY + 0.5)));
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.wheel
    @desc Scrolls vertically by default, horizontally with Shift and zooms with Control.
    !]]
    local function wheel(oEvent)
        if (tDrag or oEvent:GetWheelDelta() == 0) then return; end
        if (tLayout and tLayout.viewer and nZoom <= 1 and not oEvent:ControlDown()) then oEvent:Skip(); return; end
        local nTurns = oEvent:GetWheelRotation() / oEvent:GetWheelDelta();
        if (nTurns == 0) then return; end
        if (oEvent:ControlDown()) then
            zoom(nTurns, oEvent:GetX(), oEvent:GetY());
            return;
        end
        local nX, nY = dCanvas:GetViewStart();
        local nPixels = math.floor(nTurns * 60 + 0.5);
        if (oEvent:ShiftDown()) then
            dCanvas:Scroll(math.max(0, nX - nPixels), nY);
        else
            dCanvas:Scroll(nX, math.max(0, nY - nPixels));
        end
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.rectangle
    @desc Paints a filled rectangle with a solid outline in device pixels.
    !]]
    local function rectangle(oDC, tRect, sFill, sEdge, nWidth)
        local oPen = wx.wxPen(wx.wxColour(sEdge), nWidth, wx.wxPENSTYLE_SOLID);
        local oBrush = wx.wxBrush(wx.wxColour(sFill));
        oDC:SetPen(oPen);
        oDC:SetBrush(oBrush);
        oDC:DrawRectangle(table.unpack(tRect));
        oPen:delete();
        oBrush:delete();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.spread
    @desc Illustrates spacing and facing using anonymous card shapes. Never reads any hand contents.
    !]]
    local function spread(oDC, t, x, y, w, h)
        if (w < 20 or h < 16) then return; end
        local n = math.min(t.Capacity == 0 and 5 or t.Capacity, 7);
        local bCurve = t.Shape == "Curved" and n > 1;
        local nSpan = (n-1)*t.Spacing/100;
        local a = math.min(w/(nSpan + (bCurve and 1.6 or 1.05)), h/(bCurve and 2.2 or 1.45));
        if (a < 3) then return; end
        local oGC = wx.wxGraphicsContext.Create(oDC);
        local bUp = t.Facing == "Up";
        local oPen = wx.wxPen(wx.wxColour(bUp and "#487082" or "#86C9DC"), 1, wx.wxPENSTYLE_SOLID);
        local oPaper = wx.wxBrush(wx.wxColour(bUp and "#F4EEDC" or "#264260"));
        local oInk = wx.wxBrush(wx.wxColour(bUp and "#BB5647" or "#87BDCD"));
        oGC:SetPen(oPen);
        for i = 1, n do
            local u = n > 1 and (2*i-n-1)/(n-1) or 0;
            local r = bCurve and 0.35*u or 0;
            local cx = x+w/2+u*nSpan*a/2;
            local cy = y+h/2+(bCurve and (u*u-0.5)*0.34*a or 0);
            local c, s = a*math.cos(r), a*math.sin(r);
            for j, tPoints in ipairs({{{-0.5,-0.7},{0.5,-0.7},{0.5,0.7},{-0.5,0.7}},
                {{0,-0.28},{0.19,0},{0,0.28},{-0.19,0}}}) do
                local oPath = oGC:CreatePath();
                for k, p in ipairs(tPoints) do
                    local px, py = cx+c*p[1]-s*p[2], cy+s*p[1]+c*p[2];
                    if (k == 1) then oPath:MoveToPoint(px,py); else oPath:AddLineToPoint(px,py); end
                end
                oPath:CloseSubpath();
                oGC:SetBrush(j == 1 and oPaper or oInk);
                oGC:DrawPath(oPath);
                oPath:delete();
            end
        end
        oGC:delete();
        oPen:delete();
        oPaper:delete();
        oInk:delete();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.draw
    @desc Fits logical bounds to the viewport and paints the hierarchy and selected corners.
    !]]
    local function draw()
        local oPaint = wx.wxPaintDC(dCanvas);
        local oSize = dCanvas:GetClientSize();
        local nW, nH = oSize:GetWidth(), oSize:GetHeight();
        if (nW < 1 or nH < 1) then oPaint:delete(); return; end
        -- The bundled graphics binding accepts a concrete memory DC on every die draw.
        local oBitmap = wx.wxBitmap(nW, nH);
        local oDC = wx.wxMemoryDC();
        oDC:SelectObject(oBitmap);
        rectangle(oDC, {0, 0, nW, nH}, "#171E29", "#171E29", 1);
        local nScrollX, nScrollY = dCanvas:GetViewStart();
        local nLeft, nTop = nLeft - nScrollX, nTop - nScrollY;
        local tTable = oRoot.getBounds();
        local tCamera = {
            x = nLeft + tTable[3]*nScale/2,
            y = nTop + tTable[4]*nScale/2,
            height = math.max(tTable[3], tTable[4])*nScale*1.65,
        };
        tRects, tSelection = {}, nil;
        local tBlocked = {};

        --[[!
        @fqxn CFS.Windows.Architect.Canvas.zone
        @desc Records the hit area, draws a zone and labels it when space permits.
        !]]
        local function zone(oZone, sFill, sLine, nParentX, nParentY)
            if (tLayout and tLayout.hidden and tLayout.hidden[oZone]) then return; end
            local t = oZone.getBounds();
            local oDie = tDice[oZone];
            local tPose = bRolling and oDie and tThrows.state(oDie, nScale);
            if (tPose) then
                local p = oDie.getPool();
                local r = p and p.getBounds() or {0,0};
                t[1], t[2] = tPose.x-r[1], tPose.y-r[2];
            end
            local bRoot = oZone == oRoot;
            local nTableX = bRoot and 0 or nParentX + t[1];
            local nTableY = bRoot and 0 or nParentY + t[2];
            local nX = nLeft + math.floor(nTableX * nScale);
            local nY = nTop + math.floor(nTableY * nScale);
            local nWidth = math.max(1, nLeft + math.floor((nTableX + t[3]) * nScale) - nX);
            local nHeight = math.max(1, nTop + math.floor((nTableY + t[4]) * nScale) - nY);
            local tRect = {nX, nY, nWidth, nHeight};
            tRects[#tRects + 1] = {zone = oZone, bounds = tRect, parentX = nParentX, parentY = nParentY, die = oDie, pose = tPose};
            local bActive = oSelected == oZone;
            if (bActive and not bRolling) then tSelection = tRects[#tRects]; end
            if (oDie) then
                if (not bRolling) then
                    DieView.draw(oDC, oDie, nX + nWidth/2, nY + nHeight/2, math.min(nWidth, nHeight), nil, tCamera);
                end
                return;
            end
            local sMessage;
            if (tLayout and tLayout.preview and tLayout.links[oZone]) then
                local bPainted;
                bPainted, sMessage = tLayout.preview.paint(oDC,oZone,nX,nY,nWidth,nHeight);
                if (bPainted) then return; end
            end
            rectangle(oDC, tRect, sFill, sLine, 1);
            if (tKinds[oZone] == "DMZ") then
                local oPen = wx.wxPen(wx.wxColour("#805044"),1,wx.wxPENSTYLE_SOLID);
                oDC:SetPen(oPen);
                local x1,y1 = math.max(0,nX+1),math.max(0,nY+1);
                local x2,y2 = math.min(nW-1,nX+nWidth-2),math.min(nH-1,nY+nHeight-2);
                if (x1 < x2 and y1 < y2) then
                    local nFirst = nX+nY+12*math.ceil((x1+y1-nX-nY)/12);
                    for nSum = nFirst,x2+y2,12 do
                        local a,b = math.max(x1,nSum-y2),math.min(x2,nSum-y1);
                        oDC:DrawLine(a,nSum-a,b,nSum-b);
                    end
                end
                oPen:delete();
            elseif (bGrid) then
                -- Thin dense dots by whole intervals without changing the snap distance.
                local nStep = nSpacing * nScale;
                nStep = nStep * math.max(1, math.ceil(3 / nStep));
                local oPen = wx.wxPen(wx.wxColour("#506174"), 1, wx.wxPENSTYLE_SOLID);
                oDC:SetPen(oPen);
                for nI = math.ceil((math.max(0, nX + 2) - nLeft) / nStep), math.floor((math.min(nW, nX + nWidth - 2) - nLeft) / nStep) do
                    for nJ = math.ceil((math.max(0, nY + 2) - nTop) / nStep), math.floor((math.min(nH, nY + nHeight - 2) - nTop) / nStep) do
                        oDC:DrawPoint(nLeft + math.floor(nI * nStep), nTop + math.floor(nJ * nStep));
                    end
                end
                oPen:delete();
            end
            oDC:SetTextForeground(wx.wxColour(bActive and "#82DCFF" or "#DFEAF4"));
            local sName = oZone.getName();
            local nTextWidth, nTextHeight = oDC:GetTextExtent(sName);
            if (bRoot) then
                oDC:DrawText(sName, nX, nY - nTextHeight - 9);
            elseif (nWidth > nTextWidth + 24 and nHeight > nTextHeight + 18) then
                oDC:DrawText(sName, nX + 12, nY + 9);
            end
            if (tKinds[oZone] == "Fan" or tKinds[oZone] == "Hand") then
                spread(oDC, oZone.getSpread(), nX+6, nY+nTextHeight+14, nWidth-12, nHeight-nTextHeight-20);
            end
            local tDeck = tLayout and not tLayout.viewer and tLayout.decks[tLayout.links[oZone]];
            if (tDeck and nHeight > 3*nTextHeight+22) then
                local nCards = tLayout.deckCounts and tLayout.deckCounts[tLayout.links[oZone]] or "?";
                local sInfo = sMessage or tDeck.kind.." ("..nCards..")";
                if (oDC:GetTextExtent(sInfo)+12 < nWidth) then oDC:DrawText(sInfo,nX+6,nY+nHeight-nTextHeight-6); end
                if (oDC:GetTextExtent(tDeck.name)+12 < nWidth) then oDC:DrawText(tDeck.name,nX+6,nY+nTextHeight+12); end
            end
            for nIndex, oChild in ipairs(oZone.getChildZones()) do
                if (tKinds[oChild] == "DMZ") then
                    tBlocked[#tBlocked+1] = {oChild,nTableX,nTableY};
                elseif (tKinds[oChild] == "DicePool") then
                    zone(oChild, "#214252", "#7BD4EC", nTableX, nTableY);
                elseif (tKinds[oChild] == "PlayArea") then
                    zone(oChild,"#153B37","#7CE5C6",nTableX,nTableY);
                elseif (tKinds[oChild] == "Discard") then
                    local purpose = oChild.getPurpose();
                    if (purpose=="Play") then zone(oChild,"#204540","#77DCC1",nTableX,nTableY);
                    elseif (purpose=="Reserved") then zone(oChild,"#343942","#99A6BA",nTableX,nTableY);
                    else zone(oChild,"#41334A","#C89FD3",nTableX,nTableY); end
                elseif (tKinds[oChild] == "Deck") then
                    zone(oChild, "#55412B", "#E0B366", nTableX, nTableY);
                elseif (bRoot and nIndex == 2 and not (tLayout and tLayout.shared)) then
                    zone(oChild, "#383448", "#9183AD", nTableX, nTableY);
                else
                    zone(oChild, "#203E46", "#529F9C", nTableX, nTableY);
                end
            end
        end

        zone(oRoot, "#222F40", "#8092AB", 0, 0);
        -- Exclusions stay visible above overlapping artwork regardless of insertion order.
        for _, t in ipairs(tBlocked) do zone(t[1],"#402F31","#E79B73",t[2],t[3]); end
        if (bRolling) then
            local function mark(v,x,y,w,h)
                if (v and v.invalid) then
                    oDC:SetBrush(wx.wxTRANSPARENT_BRUSH);
                    oDC:SetPen(wx.wxPen(wx.wxColour("#FFB041"), 3, wx.wxPENSTYLE_SOLID));
                    oDC:DrawRectangle(x,y,w,h);
                end
            end
            for _, tItem in ipairs(tRects) do
                if (tItem.die) then
                    local x, y, w, h = table.unpack(tItem.bounds);
                    DieView.draw(oDC, tItem.die, x + w/2, y + h/2, math.min(w,h), tItem.pose, tCamera);
                    mark(tItem.pose,x,y,w,h);
                else
                    for d,v in pairs(tThrows.poses()) do
                        if (v.temporary and v.area == tItem.zone) then
                            local x = tItem.bounds[1]+math.floor(v.x*nScale);
                            local y = tItem.bounds[2]+math.floor(v.y*nScale);
                            local w = math.max(1,math.floor(v.size*nScale));
                            DieView.draw(oDC,d,x+w/2,y+w/2,w,tThrows.state(d,nScale),tCamera);
                            mark(v,x,y,w,w);
                        end
                    end
                end
            end
        end
        -- Paint selection last without disturbing the object order.
        if (tSelection) then
            local nX, nY, nWidth, nHeight = table.unpack(tSelection.bounds);
            local nRight, nBottom = nX + nWidth, nY + nHeight;
            local oPen = wx.wxPen(wx.wxColour("#64CEFF"), 2, wx.wxPENSTYLE_SOLID);
            oDC:SetPen(oPen);
            oDC:DrawLine(nX, nY, nRight, nY);
            oDC:DrawLine(nRight, nY, nRight, nBottom);
            oDC:DrawLine(nRight, nBottom, nX, nBottom);
            oDC:DrawLine(nX, nBottom, nX, nY);
            if (oSelected ~= oRoot and not oSelected.isPinned() and not oSelected.isLocked() and not tDice[oSelected] and tKinds[oSelected] ~= "Deck" and tKinds[oSelected] ~= "Discard") then
                for nI = 0, 2 do
                    for nJ = 0, 2 do
                        if (nI ~= 1 or nJ ~= 1) then
                            local nHX = nX + math.floor(nI * nWidth / 2);
                            local nHY = nY + math.floor(nJ * nHeight / 2);
                            rectangle(oDC, {nHX - 4, nHY - 4, 8, 8}, "#FFFFFF", "#288DC2", 1);
                        end
                    end
                end
                if (nWidth >= 42 and nHeight >= 42) then
                    local nMX, nMY = nX + nWidth - 18, nY + 18;
                    tSelection.moveX, tSelection.moveY = nMX, nMY;
                    rectangle(oDC, {nMX - 9, nMY - 9, 18, 18}, "#14354C", "#64CEFF", 1);
                    oDC:SetPen(oPen);
                    oDC:DrawLine(nMX - 6, nMY, nMX + 7, nMY);
                    oDC:DrawLine(nMX, nMY - 6, nMX, nMY + 7);
                end
            end
            oPen:delete();
        end
        oDC:SelectObject(wx.wxNullBitmap);
        oDC:delete();
        oPaint:DrawBitmap(oBitmap, 0, 0, false);
        oBitmap:delete();
        oPaint:delete();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.press
    @desc Selects the frontmost zone and captures its original bounds for dragging or edge resizing.
    !]]
    local function press(oEvent)
        dCanvas:SetFocus();
        local nX, nY = oEvent:GetX(), oEvent:GetY();
        if (bRolling) then
            if (tLayout and tLayout.viewer and not tLayout.viewer.active) then return; end
            for i = #tRects, 1, -1 do
                local tItem = tRects[i];
                local x, y, w, h = table.unpack(tItem.bounds);
                if (tItem.die and not tItem.zone.isLocked() and math.max(math.abs(nX-x-w/2), math.abs(nY-y-h/2)) <= math.min(w,h)/2) then
                    tThrows.begin(tItem, nX, nY, nScale);
                    return;
                end
            end
            for i = #tRects, 1, -1 do
                local tItem = tRects[i];
                local x,y,w,h = table.unpack(tItem.bounds);
                if (tKinds[tItem.zone] == "DicePool" and not tItem.zone.isLocked() and nX >= x and nY >= y and nX < x+w and nY < y+h) then
                    tThrows.request(tItem.zone,"all");
                    return;
                end
            end
            return;
        end
        -- Only the selected controls take priority. Interior clicks still reach the frontmost child.
        for nIndex = #tRects + (tSelection and 1 or 0), 2, -1 do
            local bOverlay = nIndex > #tRects;
            local tItem = bOverlay and tSelection or tRects[nIndex];
            if (not tItem) then return; end
            local x, y, w, h = table.unpack(tItem.bounds);
            local bGrip = tItem.moveX and math.abs(nX - tItem.moveX) <= 9 and math.abs(nY - tItem.moveY) <= 9;
            local bEdge = math.min(math.abs(nX - x), math.abs(nX - x - w), math.abs(nY - y), math.abs(nY - y - h)) <= 5;
            if (not tItem.zone.isLocked() and (not bOverlay or (tItem.zone ~= oRoot and not tItem.zone.isPinned() and (bGrip or bEdge))) and
                nX >= x - 5 and nY >= y - 5 and nX <= x + w + 5 and nY <= y + h + 5) then
                fSelect(tItem.zone);
                if (tItem.zone.isPinned() or (tKinds[tItem.zone] == "Discard" and select(3,tItem.zone.getLink()) ~= "None")) then return; end
                local nMinW, nMinH = 1, 1;
                for _, oChild in ipairs(tItem.zone.getChildZones()) do
                    local r = oChild.getBounds();
                    nMinW = math.max(nMinW, r[1] + r[3]);
                    nMinH = math.max(nMinH, r[2] + r[4]);
                end
                tDrag = {zone = tItem.zone, parentX = tItem.parentX, parentY = tItem.parentY,
                    minW = nMinW, minH = nMinH, bounds = tItem.zone.getBounds(), x = nX, y = nY,
                    left = math.abs(nX - x) <= 5, right = math.abs(nX - x - w) <= 5,
                    top = math.abs(nY - y) <= 5, bottom = math.abs(nY - y - h) <= 5};
                if (tItem.die or tKinds[tItem.zone] == "Deck" or tKinds[tItem.zone] == "Discard") then
                    tDrag.left,tDrag.right,tDrag.top,tDrag.bottom = false,false,false,false;
                end
                if (not dCanvas:HasCapture()) then dCanvas:CaptureMouse(); end
                return;
            end
        end
        if (not oRoot.isLocked()) then fSelect(oRoot); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.move
    @desc Converts pointer displacement to logical units and keeps the edited rectangle on the table.
    !]]
    local function move(oEvent)
        if (bRolling) then tThrows.move(oEvent:GetX(), oEvent:GetY()); return; end
        if (not tDrag or tDrag.zone.isPinned() or tDrag.zone.isLocked()) then return; end
        local t = tDrag;
        local nX, nY, nW, nH = table.unpack(t.bounds);
        local nDX = math.floor((oEvent:GetX() - t.x) / nScale + 0.5);
        local nDY = math.floor((oEvent:GetY() - t.y) / nScale + 0.5);
        local tRoot = t.zone.getParentZone().getBounds();
        if (not oEvent:ShiftDown()) then
            local nAnchorX = t.parentX + nX + (t.right and not t.left and nW or 0);
            local nAnchorY = t.parentY + nY + (t.bottom and not t.top and nH or 0);
            local bMove = not (t.left or t.right or t.top or t.bottom);
            local tOthers = t.zone.getParentZone().getChildZones();

            --[[!
            @fqxn CFS.Windows.Architect.Canvas.snapAxis
            @desc Aligns the moving edge with the nearest parent or sibling edge within six screen pixels. Grid rounding is the fallback.
            !]]
            local function snapAxis(nAxis, nDelta, nAnchor, nCross, nSpan)
                if (nDelta == 0) then return 0; end
                local nOther = 3 - nAxis;
                local nEdge = t.bounds[nAxis] + nDelta;
                if (not bMove and ((nAxis == 1 and t.right and not t.left) or (nAxis == 2 and t.bottom and not t.top))) then
                    nEdge = nEdge + t.bounds[nAxis + 2];
                end
                local nBest;

                --[[!
                @fqxn CFS.Windows.Architect.Canvas.considerEdge
                @desc Compares both ends for translation and just the dragged end for resizing.
                !]]
                local function considerEdge(nTarget)
                    local nGap = nTarget - nEdge;
                    if (bMove and math.abs(nGap - t.bounds[nAxis + 2]) < math.abs(nGap)) then
                        nGap = nGap - t.bounds[nAxis + 2];
                    end
                    if (math.abs(nGap) * nScale <= 6 and (not nBest or math.abs(nGap) < math.abs(nBest))) then
                        nBest = nGap;
                    end
                end

                considerEdge(0);
                considerEdge(tRoot[nAxis + 2]);
                for _, oOther in ipairs(tOthers) do
                    if (oOther ~= t.zone) then
                        local r = oOther.getBounds();
                        if (nCross <= r[nOther] + r[nOther + 2] and nCross + nSpan >= r[nOther]) then
                            considerEdge(r[nAxis]);
                            considerEdge(r[nAxis] + r[nAxis + 2]);
                        end
                    end
                end
                if (nBest) then return nDelta + nBest; end
                if (bSnap) then return math.floor((nAnchor + nDelta) / nSpacing + 0.5) * nSpacing - nAnchor; end
                return nDelta;
            end
            local nRawX = nDX;
            nDX = snapAxis(1, nDX, nAnchorX, nY + (bMove and nDY or 0), nH);
            nDY = snapAxis(2, nDY, nAnchorY, nX + (bMove and nRawX or 0), nW);
        end
        if (t.left or t.right or t.top or t.bottom) then
            if (t.left) then
                nDX = math.max(-nX, math.min(nDX, nW - t.minW));
                nX, nW = nX + nDX, nW - nDX;
            elseif (t.right) then
                nW = math.max(t.minW, math.min(nW + nDX, tRoot[3] - nX));
            end
            if (t.top) then
                nDY = math.max(-nY, math.min(nDY, nH - t.minH));
                nY, nH = nY + nDY, nH - nDY;
            elseif (t.bottom) then
                nH = math.max(t.minH, math.min(nH + nDY, tRoot[4] - nY));
            end
        else
            nX = math.max(0, math.min(nX + nDX, tRoot[3] - nW));
            nY = math.max(0, math.min(nY + nDY, tRoot[4] - nH));
        end
        if (tLayout and tLayout.applyBounds) then
            if (not tLayout.applyBounds({[t.zone]={nX,nY,nW,nH}})) then return; end
        else
            t.zone.setBounds(nX, nY, nW, nH);
        end
        fChanged();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.release
    @desc Ends the current drag, including capture loss to another application.
    !]]
    local function release(oEvent)
        if (bRolling) then
            tThrows.release(not oEvent or oEvent:GetEventType() ~= wx.wxEVT_LEFT_UP);
            return;
        end
        tDrag = nil;
        if (dCanvas:HasCapture()) then dCanvas:ReleaseMouse(); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.resize
    @desc Invalidates the fitted table when a splitter or the frame changes size.
    !]]
    local function resize(oEvent)
        viewport();
        dCanvas:Refresh(false);
        oEvent:Skip();
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.refresh
    @desc Updates the selected outline and the design grid.
    !]]
    local function refresh(oZone, bShowGrid, bSnapToGrid, nGridUnits)
        bSnap, nSpacing = bSnapToGrid, nGridUnits;
        oSelected, bGrid = oZone, bShowGrid;
        viewport();
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.rollMode
    @desc Switches between transient die throws and saved placement edits.
    !]]
    local function rollMode(bEnabled)
        release();
        tThrows.reset();
        for oZone in pairs(tRollDice) do tRollDice[oZone] = nil; end
        if (bEnabled) then
            for oZone, oDie in pairs(tDice) do tRollDice[oZone] = oDie; end
        end
        bRolling = bEnabled;
        dCanvas:Refresh(false);
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.activate
    @desc Clears stale hit targets and resets the viewport when switching player profiles.
    !]]
    local function activate(tNew)
        release();
        tRects, tSelection = {}, nil;
        if (tNew) then
            tLayout, oRoot, tKinds, tDice = tNew, tNew.root, tNew.kinds, tNew.dice;
            oSelected, nZoom = oRoot, 1;
            dCanvas:Scroll(0, 0);
        end
    end

    --[[!
    @fqxn CFS.Windows.Architect.Canvas.context
    @desc Finds the topmost drawn object at the pointer without starting a drag.
    !]]
    local function context(oEvent)
        if (bRolling) then
            if (oEvent:GetEventType() ~= wx.wxEVT_RIGHT_UP or (tLayout and tLayout.viewer and not tLayout.viewer.active)) then return; end
            local mx,my = oEvent:GetX(),oEvent:GetY();
            for n = 1,2 do
                for i = #tRects,1,-1 do
                    local t = tRects[i];
                    local x,y,w,h = table.unpack(t.bounds);
                    if ((n == 1) == (t.die ~= nil) and not t.zone.isLocked() and mx >= x and my >= y and mx < x+w and my < y+h) then
                        local k = tKinds[t.zone];
                        if (t.die or not k or k == "Zone" or k == "DicePool") then tThrows.options(t.zone,t.die); end
                        return;
                    end
                end
            end
            return;
        end
        if (tDrag or not tLayout or not tLayout.context) then return; end
        local nX, nY = oEvent:GetX(), oEvent:GetY();
        for i = #tRects, 1, -1 do
            local x, y, w, h = table.unpack(tRects[i].bounds);
            if (not tRects[i].zone.isLocked() and nX >= x and nY >= y and nX < x+w and nY < y+h) then
                dCanvas:SetFocus();
                tLayout.context(dCanvas, tRects[i].zone, oEvent:GetEventType() == wx.wxEVT_LEFT_DCLICK);
                return;
            end
        end
    end

    dCanvas:Connect(wx.wxEVT_RIGHT_UP, context);
    dCanvas:Connect(wx.wxEVT_LEFT_DCLICK, context);
    dCanvas:Connect(wx.wxEVT_MOUSEWHEEL, wheel);
    dCanvas:Connect(wx.wxEVT_PAINT, draw);
    dCanvas:Connect(wx.wxEVT_SIZE, resize);
    dCanvas:Connect(wx.wxEVT_LEFT_DOWN, press);
    dCanvas:Connect(wx.wxEVT_MOTION, move);
    dCanvas:Connect(wx.wxEVT_LEFT_UP, release);
    dCanvas:Connect(wx.wxEVT_MOUSE_CAPTURE_LOST, release);
    return {panel = dCanvas, activate = activate, refresh = refresh, zoom = zoom, rollMode = rollMode};
end

return Canvas;
