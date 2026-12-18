--[[!
@fqxn CFS.Windows.Architect.TableView
@desc A top-down map of layout geometry. Camera movement has no access to card faces.
!]]
local wx = require("wx");
local TableLayout = require("Architect.TableLayout");
local TableView = {};
local tColors = {"#74D6F7","#F4BE70","#97DBA4","#D7A9FC","#FA9E9E","#7BE3CC"};

--[[!
@fqxn CFS.Windows.Architect.TableView.create
@desc Add a map with seat focus, pointer zoom and camera history to a preview.
@param any dParent Parent window.
@param any oBody Vertical sizer.
@ret table tView Controls and plan updater.
!]]
function TableView.create(dParent, oBody)
    local oBar = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oFull = wx.wxButton(dParent, wx.wxID_ANY, "Overview");
    local oHome = wx.wxButton(dParent, wx.wxID_ANY, "Home");
    local oBack = wx.wxButton(dParent, wx.wxID_ANY, "Back");
    local oSeat = wx.wxChoice(dParent, wx.wxID_ANY, wx.wxDefaultPosition, wx.wxSize(130,-1), {});
    for _, o in ipairs({oFull,oHome,oBack}) do oBar:Add(o,0,wx.wxRIGHT,5); end
    oBar:Add(oSeat,1,wx.wxALIGN_CENTER_VERTICAL);
    oSeat:SetToolTip("Focus the camera without changing the viewing player.");
    oBody:Add(oBar,0,wx.wxEXPAND + wx.wxBOTTOM,8);
    local dMap = wx.wxPanel(dParent,wx.wxID_ANY);
    dMap:SetBackgroundStyle(wx.wxBG_STYLE_PAINT);
    oBody:Add(dMap,1,wx.wxEXPAND);
    oBody:Add(wx.wxStaticText(dParent,wx.wxID_ANY,
        "Click a seat to focus. Drag to pan. Scroll to zoom. The compass center returns home."),
        0,wx.wxTOP,6);
    local tPlan, tCamera, tDrag;
    local tHistory, tMarkers = {}, {};
    local nW, nH, nScale = 1,1,1;
    local function refresh()
        oBack:Enable(#tHistory > 0);
        oSeat:SetSelection(tCamera and tCamera.seat == 0 and tPlan.count+1 or tCamera and tCamera.seat or 0);
        dMap:Refresh(false);
    end
    local function remember()
        if (#tHistory >= 32) then table.remove(tHistory,1); end
        tHistory[#tHistory+1] = tCamera;
    end
    local function focus(i)
        if (not tPlan) then return; end
        if (tCamera) then remember(); end
        local t = i and tPlan.areas[i];
        if (t) then
            tCamera = {x=t.x,y=t.y,w=t.w,h=t.h,a=-t.angle,zoom=1,seat=i};
        else
            tCamera = {x=(tPlan.minX+tPlan.maxX)/2,y=(tPlan.minY+tPlan.maxY)/2,
                w=tPlan.maxX-tPlan.minX,h=tPlan.maxY-tPlan.minY,a=0,zoom=1};
        end
        refresh();
    end
    local function home()
        if (tPlan) then focus(tPlan.home); end
    end
    oFull:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function() focus(); end);
    oHome:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,home);
    oBack:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED,function()
        if (#tHistory > 0) then tCamera = table.remove(tHistory); refresh(); end
    end);
    oSeat:Connect(wx.wxEVT_COMMAND_CHOICE_SELECTED,function()
        local i = oSeat:GetSelection();
        focus(i > 0 and (i > tPlan.count and 0 or i) or nil);
    end);

    --[[!
    @fqxn CFS.Windows.Architect.TableView.update
    @desc Refit the overview after the designer changes the lineup.
    @param table tSeats Player layouts.
    @param table tShared Shared layout.
    @param number nHome Viewer seat.
    !]]
    local function update(tSeats,tShared,nHome)
        tHistory, tMarkers, tCamera, tDrag = {}, {}, nil, nil;
        tPlan = #tSeats > 0 and TableLayout.build(tSeats,tShared,nHome) or nil;
        oSeat:Clear();
        oSeat:Append("Whole table");
        for i,t in ipairs(tSeats) do oSeat:Append(i.." - "..t.profile.getName()); end
        if (tPlan and tPlan.areas[0]) then oSeat:Append("Shared Table"); end
        for _,o in ipairs({oFull,oHome,oSeat}) do o:Enable(tPlan ~= nil); end
        if (tPlan) then focus(); else refresh(); end
    end
    local function screen(x,y)
        local c,s = math.cos(tCamera.a), math.sin(tCamera.a);
        local dx,dy = x-tCamera.x,y-tCamera.y;
        return nW/2+(dx*c-dy*s)*nScale,nH/2+(dx*s+dy*c)*nScale;
    end
    local function offset(x,y)
        local c,s = math.cos(tCamera.a), math.sin(tCamera.a);
        return (x*c+y*s)/nScale,(y*c-x*s)/nScale;
    end

    --[[!
    @fqxn CFS.Windows.Architect.TableView.render
    @desc Paint the table, layout footprints and compass into a memory DC.
    @param any oDC Memory device context.
    @param number w Map width.
    @param number h Map height.
    !]]
    local function render(oDC,w,h)
        local g = wx.wxGraphicsContext.Create(oDC);
        local tPens,tBrushes = {},{};
        local function style(sLine,sFill)
            tPens[sLine] = tPens[sLine] or wx.wxPen(wx.wxColour(sLine),1,wx.wxPENSTYLE_SOLID);
            tBrushes[sFill] = tBrushes[sFill] or wx.wxBrush(wx.wxColour(sFill));
            g:SetPen(tPens[sLine]); g:SetBrush(tBrushes[sFill]);
        end
        local function label(x,y,sText,sColor,nMax)
            local a,b = oDC:GetTextExtent(sText);
            if (a > nMax) then return false; end
            g:SetFont(dMap:GetFont(),wx.wxColour(sColor));
            g:DrawText(sText,x-a/2,y-b/2);
            return true;
        end
        style("#141D2B","#141D2B");
        g:DrawRectangle(0,0,w,h);
        tMarkers = {};
        if (tPlan) then
            nW,nH = math.max(1,w-120),h;
            nScale = math.max(0.000001,math.min((nW-48)/tCamera.w,(h-52)/tCamera.h)*tCamera.zoom);
            local oPath = g:CreatePath();
            local tPoints = tPlan.outline;
            for i,p in ipairs(tPoints) do
                local prev, nxt = tPoints[(i-2)%#tPoints+1], tPoints[i%#tPoints+1];
                local x,y = screen(p[1],p[2]);
                local a,b = screen(prev[1],prev[2]);
                local u,v = screen(nxt[1],nxt[2]);
                local r = math.min(0.22,16/math.max(1,math.sqrt((x-a)^2+(y-b)^2)));
                local x1,y1 = x+(a-x)*r,y+(b-y)*r;
                if (i == 1) then oPath:MoveToPoint(x1,y1); else oPath:AddLineToPoint(x1,y1); end
                r = math.min(0.22,16/math.max(1,math.sqrt((u-x)^2+(v-y)^2)));
                oPath:AddCurveToPoint(x,y,x,y,x+(u-x)*r,y+(v-y)*r);
            end
            oPath:CloseSubpath();
            style("#5C8B96","#1C3B44"); g:DrawPath(oPath); oPath:delete();
            local tSeen = {};
            for i = 0,tPlan.count do
                local t = tPlan.areas[i];
                if (t) then
                    local x,y = screen(t.x,t.y);
                    local a,b = t.w*nScale,t.h*nScale;
                    local sColor = i == 0 and "#E9D39C" or tColors[(i-1)%#tColors+1];
                    local bRepeat = tSeen[t.source];
                    tSeen[t.source] = true;
                    g:PushState(); g:Translate(x,y); g:Rotate(t.angle+tCamera.a);
                    style(sColor,i == 0 and "#433C30" or "#233247");
                    g:DrawRoundedRectangle(-a/2,-b/2,a,b,math.min(5,a/6,b/6));
                    local function children(oZone,nX,nY)
                        for _, oChild in ipairs(oZone.getChildZones()) do
                            if (not bRepeat or oChild.getAccess().draft().Scope ~= "Game") then
                                local v = oChild.getBounds();
                                local px,py = nX+v[1]*nScale,nY+v[2]*nScale;
                                local cw,ch = v[3]*nScale,v[4]*nScale;
                                local sKind = t.source.kinds[oChild];
                                style(sKind and sColor or "#52667D",sKind == "DMZ" and "#773E4D" or "#30465B");
                                g:DrawRectangle(px,py,cw,ch);
                                children(oChild,px,py);
                                if (tCamera.seat == i and sKind and ch > 20 and cw > 45 and #oChild.getChildZones() == 0) then
                                    label(px+cw/2,py+ch/2,oChild.getName(),"#EDF4FA",cw-6);
                                end
                            end
                        end
                    end
                    children(t.source.root,-a/2-t.left*nScale,-b/2-t.top*nScale);
                    g:PopState();
                    local sName = i == 0 and "Shared" or i.."  "..t.source.profile.getName();
                    local nText = oDC:GetTextExtent(sName);
                    if (nText+12 > (i == 0 and a or math.min(a,b))) then sName = i == 0 and "S" or tostring(i); end
                    nText = oDC:GetTextExtent(sName);
                    if (math.min(a,b) >= 19) then
                        local py = y - (tCamera.seat == i and b/2+11 or 0);
                        style(sColor,"#101925");
                        g:DrawRoundedRectangle(x-nText/2-5,py-10,nText+10,20,4);
                        label(x,py,sName,sColor,nText+2);
                    end
                end
            end
            local cx,cy = w-65,76;
            style("#62788F","#101925");
            g:DrawEllipse(cx-58,cy-58,116,116);
            local function marker(i,x,y,r,sText,sColor)
                tMarkers[#tMarkers+1] = {seat=i,x=x,y=y,r=r};
                style(sColor,"#22334B");
                g:DrawEllipse(x-r,y-r,2*r,2*r);
                label(x,y,sText,sColor,2*r);
            end
            marker(-1,cx,cy,21,"Home","#FFFFFF");
            label(cx+60*math.sin(tCamera.a),cy-60*math.cos(tCamera.a),"N","#FFFFFF",20);
            for i,t in ipairs(tPlan.areas) do
                local a = t.angle+tCamera.a;
                local sColor = tColors[(i-1)%#tColors+1];
                if (tPlan.count <= 12 or i == tPlan.home or i == tCamera.seat) then
                    marker(i,cx-41*math.sin(a),cy+41*math.cos(a),10,tostring(i),sColor);
                end
            end
        else
            label(w/2,h/2,"Choose a valid player count.","#FFFFFF",w);
        end
        g:delete();
        for _,o in pairs(tPens) do o:delete(); end
        for _,o in pairs(tBrushes) do o:delete(); end
    end
    dMap:Connect(wx.wxEVT_PAINT,function()
        local oPaint = wx.wxPaintDC(dMap);
        local tSize = dMap:GetClientSize();
        local w,h = tSize:GetWidth(),tSize:GetHeight();
        if (w > 0 and h > 0) then
            local oBitmap = wx.wxBitmap(w,h);
            local oDC = wx.wxMemoryDC();
            oDC:SelectObject(oBitmap);
            render(oDC,w,h);
            oDC:SelectObject(wx.wxNullBitmap);
            oDC:delete();
            oPaint:DrawBitmap(oBitmap,0,0,false);
            oBitmap:delete();
        end
        oPaint:delete();
    end);
    dMap:Connect(wx.wxEVT_SIZE,function(e) dMap:Refresh(false); e:Skip(); end);
    dMap:Connect(wx.wxEVT_LEFT_DOWN,function(e)
        if (not tCamera) then return; end
        tDrag = {x=e:GetX(), y=e:GetY(), camera=tCamera};
        dMap:CaptureMouse();
    end);
    dMap:Connect(wx.wxEVT_MOUSE_CAPTURE_LOST,function() tDrag = nil; end);
    dMap:Connect(wx.wxEVT_MOTION,function(e)
        if (not tDrag) then return; end
        local x,y = e:GetX()-tDrag.x,e:GetY()-tDrag.y;
        if (not tDrag.moved and x*x+y*y < 16) then return; end
        if (not tDrag.moved) then remember(); tDrag.moved = true; end
        local dx,dy = offset(x,y);
        local t = tDrag.camera;
        tCamera = {x=t.x-dx,y=t.y-dy,w=t.w,h=t.h,a=t.a,zoom=t.zoom,seat=t.seat};
        refresh();
    end);
    dMap:Connect(wx.wxEVT_LEFT_UP,function(e)
        local t = tDrag;
        tDrag = nil;
        if (dMap:HasCapture()) then dMap:ReleaseMouse(); end
        if (not t or t.moved) then return; end
        local x,y = e:GetX(),e:GetY();
        for _,m in ipairs(tMarkers) do
            if ((x-m.x)^2+(y-m.y)^2 <= m.r^2) then
                if (m.seat == -1) then home(); else focus(m.seat); end
                return;
            end
        end
        local dx,dy = offset(x-nW/2,y-nH/2);
        for i,r in pairs(tPlan.areas) do
            local a,b = dx+tCamera.x-r.x,dy+tCamera.y-r.y;
            local c,s = math.cos(r.angle),math.sin(r.angle);
            if (math.abs(a*c+b*s) <= r.w/2 and math.abs(b*c-a*s) <= r.h/2) then
                focus(i); return;
            end
        end
    end);
    dMap:Connect(wx.wxEVT_MOUSEWHEEL,function(e)
        if (not tCamera or tDrag) then return; end
        local t = tCamera;
        local z = math.max(0.35, math.min(32,t.zoom*1.2^(e:GetWheelRotation()/120)));
        local dx,dy = offset(e:GetX()-nW/2,e:GetY()-nH/2);
        if (not t.wheel) then remember(); end
        tCamera = {x=t.x+dx*(1-t.zoom/z),y=t.y+dy*(1-t.zoom/z),
            w=t.w,h=t.h,a=t.a,zoom=z,seat=t.seat,wheel=true};
        refresh();
    end);
    return {update=update, panel=dMap, overview=oFull, home=oHome, back=oBack, seat=oSeat};
end

return TableView;
