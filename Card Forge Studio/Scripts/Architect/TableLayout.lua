--[[!
@fqxn CFS.Architect.TableLayout
@desc Build a disposable top-down seating plan in Architect table units.
!]]
local TableLayout = {};

--[[!
@fqxn CFS.Architect.TableLayout.distribute
@desc Adjust the existing mix one player at a time. Respect each profile's limits
    and reverse the tie order when removing players.
@param table tCounts Current counts in profile order.
@param table tLimits Minimum and maximum pairs.
@param number nTotal Requested number of seats.
@ret table tResult Adjusted counts.
!]]
function TableLayout.distribute(tCounts, tLimits, nTotal)
    local tResult, nCurrent = {}, 0;
    for i, n in ipairs(tCounts) do
        tResult[i] = math.max(tLimits[i][1], math.min(n, tLimits[i][2]));
        nCurrent = nCurrent + tResult[i];
    end
    while (nCurrent ~= nTotal) do
        local bAdd = nCurrent < nTotal;
        local nBest;
        for i, n in ipairs(tResult) do
            if (bAdd and n < tLimits[i][2] and (not nBest or n < tResult[nBest])) or
                (not bAdd and n > tLimits[i][1] and (not nBest or n >= tResult[nBest])) then
                nBest = i;
            end
        end
        assert(nBest, "Player count outside profile limits.");
        local nStep = bAdd and 1 or -1;
        tResult[nBest], nCurrent = tResult[nBest]+nStep, nCurrent+nStep;
    end
    return tResult;
end

--[[!
@fqxn CFS.Architect.TableLayout.build
@desc Give each player an equal angular sector. Fit the inner edge outside the shared
    area and inside its sector so adjacent layouts cannot overlap.
@param table tSeats Player layouts in seat order.
@param table tShared Shared layout.
@param number nHome Seat facing forward at the bottom of the overview.
@ret table tPlan Oriented rectangles, outline and extents.
!]]
function TableLayout.build(tSeats, tShared, nHome)
    local nCount = #tSeats;
    assert(nCount >= 1 and nCount <= 99 and tSeats[nHome], "Invalid table seats.");
    local tPlan = {areas={}, outline={}, home=nHome, count=nCount};
    local nGap, nInner, nDepth = 50, 0, 0;
    local l, r, u, b;
    for _, oZone in ipairs(tShared.root.getChildZones()) do
        local t = oZone.getBounds();
        l, r = math.min(l or t[1],t[1]), math.max(r or 0,t[1]+t[3]);
        u, b = math.min(u or t[2],t[2]), math.max(b or 0,t[2]+t[4]);
    end
    if (l) then
        local w, h = r-l+2*nGap, b-u+2*nGap;
        tPlan.areas[0] = {x=0, y=0, w=w, h=h, angle=0, left=l-nGap, top=u-nGap, source=tShared};
        nInner = nCount <= 2 and h/2 or math.sqrt(w*w+h*h)/2;
    end
    local nHalf = math.pi/nCount;
    local nWidth = 0;
    for i, tSource in ipairs(tSeats) do
        local t = tSource.root.getBounds();
        local a = (i-nHome)*2*nHalf;
        tPlan.areas[i] = {w=t[3], h=t[4], angle=a, left=0, top=0, source=tSource};
        nWidth, nDepth = math.max(nWidth,t[3]), math.max(nDepth,t[4]);
    end
    if (nCount >= 3) then nInner = math.max(nInner, (nWidth/2+nGap)/math.tan(nHalf)); end
    nInner = nInner+nGap;
    for i, t in ipairs(tPlan.areas) do
        local nRadius = nInner+t.h/2;
        t.x, t.y = -math.sin(t.angle)*nRadius, math.cos(t.angle)*nRadius;
    end
    local function point(x,y)
        local t = tPlan;
        t.minX, t.maxX = math.min(t.minX or x,x), math.max(t.maxX or x,x);
        t.minY, t.maxY = math.min(t.minY or y,y), math.max(t.maxY or y,y);
        t.outline[#t.outline+1] = {x,y};
    end
    if (nCount < 3) then
        local w = math.max(nWidth,r and r-l+2*nGap or 0)/2+nGap;
        local y = nInner+nDepth+nGap;
        local yTop = nCount == 2 and -y or (u and -(b-u)/2-2*nGap or 0);
        point(-w,yTop); point(w,yTop); point(w,y); point(-w,y);
    else
        -- Trim unused corners of the seating polygon, leaving a rim around each seat.
        local y = nInner+nDepth+nGap;
        local x = math.min(y*math.tan(nHalf), math.max(nWidth/2+2*nGap,y*math.tan(nHalf)*0.62));
        for _, t in ipairs(tPlan.areas) do
            local c, s = math.cos(t.angle), math.sin(t.angle);
            point(c*x-s*y,s*x+c*y);
            point(-c*x-s*y,-s*x+c*y);
        end
    end
    return tPlan;
end

return TableLayout;
