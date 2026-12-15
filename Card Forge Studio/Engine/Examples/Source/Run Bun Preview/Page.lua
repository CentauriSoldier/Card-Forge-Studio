-- Hot-seat table. Only the current seat's projection participates in layout and hit testing.
local wx = require("wx");
local floor = math.floor;
return function(oParent, fDeal, tImages, fRelease)
    local oGame = fDeal();
    local tView = oGame.view("Dog");
    local oFrame = wx.wxFrame(oParent, wx.wxID_ANY, "Run Bun!  /  Local preview",
        wx.wxDefaultPosition, wx.wxSize(1360, 860), wx.wxDEFAULT_FRAME_STYLE);
    oFrame:SetMinClientSize(wx.wxSize(940, 640));
    local oPanel = wx.wxPanel(oFrame, wx.wxID_ANY);
    oPanel:SetBackgroundStyle(wx.wxBG_STYLE_PAINT);
    local oTimer = wx.wxTimer(oPanel);
    local tCache, tHits, tFrom, tCurrent = {}, {}, {}, {};
    local sCover, tHover, tSelected, sHint;
    local nStep, bClosed = 12, false;
    local Page = {Frame = oFrame, Control = oPanel};
    local oText = wx.wxFont(10, wx.wxFONTFAMILY_SWISS, wx.wxFONTSTYLE_NORMAL, wx.wxFONTWEIGHT_NORMAL);
    local oBold = wx.wxFont(11, wx.wxFONTFAMILY_SWISS, wx.wxFONTSTYLE_NORMAL, wx.wxFONTWEIGHT_BOLD);
    local oTitle = wx.wxFont(16, wx.wxFONTFAMILY_ROMAN, wx.wxFONTSTYLE_NORMAL, wx.wxFONTWEIGHT_BOLD);
    local tColors = {};
    for sName, sHex in pairs({Ink = "#091422", Shade = "#040C15", Deep = "#0B2130", Sea = "#154948",
        Surface = "#163745", Gold = "#FAC87A", Edge = "#40656A", Pale = "#F8EFD8", Mint = "#68E5C0"}) do
        local oColor = wx.wxColour(sHex);
        tColors[sName] = {Color = oColor, Brush = wx.wxBrush(oColor),
            Pen = wx.wxPen(oColor, 1, wx.wxPENSTYLE_SOLID)};
    end
    local function clearCache()
        for _, oBitmap in pairs(tCache) do oBitmap:delete(); end
        tCache = {};
    end
    local function resetView()
        tHover, tSelected, sHint = nil, nil, nil;
        tHits, tFrom, tCurrent = {}, {}, {};
        nStep = 12;
        oTimer:Stop();
        oPanel:Refresh(false);
    end
    local function hit(nX, nY)
        for i = #tHits, 1, -1 do
            local r = tHits[i];
            if (nX >= r.X and nX < r.X + r.W and nY >= r.Y and nY < r.Y + r.H) then return r; end
        end
    end
    local function move(sAction, sZone, nIndex)
        local sSeat = tView.Seat;
        local bOK, sReason = oGame.request(sSeat, tView.Revision, sAction,
            tSelected and tSelected.Card.ID, sZone, nIndex);
        if (not bOK) then sHint = sReason; return; end
        tFrom, nStep = tCurrent, 0;
        tView = oGame.view(sSeat);
        if (sAction == "Draw") then
            local tHand = tView.Zones[sSeat.." hand"];
            tFrom[tHand[#tHand].ID] = tFrom[tView.Deck.." deck"];
        end
        tHits, tHover, tSelected, sHint = {}, nil, nil, nil;
        oTimer:Start(16);
    end
    function Page.status()
        if (sCover) then return "Covered", sCover; end
        return tView.Phase, tView.Seat, tView.Revision;
    end
    function Page.click(nX, nY)
        local r = hit(nX, nY);
        local sAction = r and r.Action;
        if (sCover) then
            if (sAction == "Reveal") then
                tView, sCover = oGame.view(sCover), nil;
                resetView();
            end
        elseif (sAction == "Leave") then
            oFrame:Close();
            return;
        elseif (sAction == "Restart") then
            oGame = fDeal();
            tView = oGame.view(tView.Seat);
            resetView();
        elseif (sAction == "Dog" or sAction == "Bun A" or sAction == "Bun B") then
            if (sAction ~= tView.Seat) then
                sCover, tView = sAction, nil;
                resetView();
                clearCache();
            end
        elseif (sAction) then
            move(sAction);
        elseif (r and r.Zone:match("^Brace") and tSelected and tSelected.Card.Type == "Chase") then
            move("Play", r.Zone, r.Index);
        elseif (r and r.Card.ID and (r.Zone == tView.Seat.." hand" or r.Zone == "Center"
            or r.Zone == "Choice "..tView.Seat:sub(-1))) then
            tSelected = (not tSelected or tSelected.Card.ID ~= r.Card.ID) and r or nil;
            sHint = nil;
        else
            tSelected, sHint = nil, nil;
        end
        oPanel:Refresh(false);
    end

    function Page.paint(dc, w, h)
        if (w < 2 or h < 2 or bClosed) then return; end
        tHits, tCurrent = {}, {};
        local function box(x, y, a, b, sFill, sEdge, nRadius)
            dc:SetBrush(tColors[sFill].Brush);
            dc:SetPen(tColors[sEdge or sFill].Pen);
            dc:DrawRoundedRectangle(floor(x), floor(y), floor(a), floor(b), nRadius or 7);
        end
        local function label(sText, x, y, sColor, oFont)
            dc:SetFont(oFont or oText);
            dc:SetTextForeground(tColors[sColor or "Pale"].Color);
            local nWidth, nHeight = dc:GetTextExtent(sText);
            dc:DrawText(sText, floor(x - nWidth / 2), floor(y - nHeight / 2));
        end
        local function button(sKey, sText, x, y, a, bOn)
            table.insert(tHits, {X = x, Y = y, W = a, H = 32, Action = sKey});
            box(x, y, a, 32, bOn and "Gold" or "Surface", bOn and "Gold" or "Edge");
            label(sText, x + a / 2, y + 16, bOn and "Ink" or "Pale", oBold);
        end
        local function image(sPath, x, y, a)
            a = floor(a);
            local b = floor(a * 15 / 11 + 0.5);
            local sKey = sPath.."/"..a;
            if (not tCache[sKey]) then
                local oScaled = tImages[sPath]:Scale(a, b, wx.wxIMAGE_QUALITY_HIGH);
                tCache[sKey] = wx.wxBitmap(oScaled);
                oScaled:delete();
            end
            dc:DrawBitmap(tCache[sKey], floor(x), floor(y), true);
        end
        dc:GradientFillLinear(wx.wxRect(0, 0, w, h), tColors.Sea.Color, tColors.Ink.Color, wx.wxSOUTH);
        if (sCover) then
            label("Pass the table to "..sCover, w / 2, h / 2 - 38, "Gold", oTitle);
            button("Reveal", "Reveal hand", w / 2 - 80, h / 2, 160, true);
            return;
        end
        local v, z = tView, tView.Zones;
        local nScale = math.min(w / 1200, (h - 120) / 640);
        local nSmall, nLarge = floor(85 * nScale), floor(155 * nScale);
        local nMid, nTop, nLow = floor((h - 100) * .46 + 54), 88, h - 54;
        local function card(sZone, i, x, y, a, bMark)
            local tCard = z[sZone][i];
            local b = floor(a * 15 / 11 + .5);
            local bChosen = tSelected and tSelected.Card.ID == tCard.ID;
            x, y = floor(x - a / 2), floor(y - (bChosen and 13 or 0));
            local r = {X = x, Y = y, W = a, H = b, Card = tCard, Zone = sZone, Index = i};
            table.insert(tHits, r);
            local sKey = tCard.ID or sZone;
            tCurrent[sKey] = r;
            local tOld = tFrom[sKey];
            if (nStep < 12 and tOld) then
                local nEase = (1 - nStep / 12)^3;
                x, y = x + (tOld.X - x) * nEase, y + (tOld.Y - y) * nEase;
            end
            box(x + 3, y + 5, a + 2, b + 2, "Shade");
            if (bChosen or bMark or (tHover and tHover.Card == tCard)) then
                box(x - 3, y - 3, a + 6, b + 6, bMark and "Mint" or "Gold");
            end
            image(tCard.Image, x, y, a);
        end
        local function pair(sZone, x, y)
            local bBrace = sZone:match("^Brace");
            for i = 1, #z[sZone] do
                local bTarget = v.Owner == "Bun "..sZone:sub(-1) and v.Target == i;
                card(sZone, i, x + (i - 1.5) * (nSmall + 8), y, nSmall,
                    bBrace and (bTarget or (tSelected and tSelected.Card.Type == "Chase")));
            end
        end
        box(-5, -6, w + 10, 61, "Ink");
        label("RUN BUN!", 81, 27, "Gold", oTitle);
        for i, sSeat in ipairs({"Dog", "Bun A", "Bun B"}) do
            button(sSeat, sSeat, 162 + (i - 1) * 90, 11, 82, v.Seat == sSeat);
        end
        label("Dog turn   /   Local preview", (w + 216) / 2, 27, "Mint");
        button("Restart", "Restart", w - 220, 11, 91);
        button("Leave", "Leave table", w - 121, 11, 110);
        local tOrder = {Dog = {"Bun A", "Bun B"}, ["Bun A"] = {"Bun B", "Dog"}, ["Bun B"] = {"Dog", "Bun A"}};
        for i, sSeat in ipairs(tOrder[v.Seat]) do
            local x = w * (i == 1 and .21 or .79);
            local sHand = sSeat.." hand";
            label(sSeat.."    /    "..#z[sHand].." in hand", x, 71, "Pale", oBold);
            if (sSeat == "Dog") then card("Dog", 1, x - nSmall, nTop, nSmall);
            else pair("Brace "..sSeat:sub(-1), x - nSmall * .82, nTop); end
            for j = 1, #z[sHand] do card(sHand, j, x + nSmall * (.55 + j * .22), nTop, nSmall); end
        end
        label("ALMANAC    /    INTERVAL", w / 2, 71, "Gold");
        pair("Day and interval", w / 2, nTop);
        for i, sDeck in ipairs({"Havoc", "Survival"}) do
            for j, sSuffix in ipairs({" deck", " discard"}) do
                local x = w * (i == 1 and .11 or .89) + (j - 1.5) * (nSmall + 18);
                local sZone = sDeck..sSuffix;
                local nCount = #z[sZone];
                label((j == 1 and sDeck or "Discard").."  "..nCount, x, nMid - 17, "Gold");
                box(x - nSmall / 2 - 3, nMid - 3, nSmall + 6, nSmall * 15 / 11 + 6, "Deep", "Edge");
                if (nCount > 0) then card(sZone, nCount, x, nMid, nSmall); end
            end
        end
        local nCount = #z.Center;
        local nGap = math.min(nSmall + 8, (w * .52 - nSmall) / math.max(1, nCount - 1));
        if (nCount == 0) then
            label("Play area", w / 2, nMid + nSmall * .48, "Mint", oTitle);
            label("Select a card below, then play or discard", w / 2, nMid + nSmall * .48 + 28);
        end
        for i = 1, nCount do card("Center", i, w / 2 + (i - (nCount + 1) / 2) * nGap, nMid, nSmall); end
        if (v.Seat == "Dog") then
            card("Dog", 1, w * .125, nLow - nLarge * 1.37, nLarge);
        else
            for i, sZone in ipairs({"Brace ", "Choice "}) do
                local x, y = w * (i == 1 and .125 or .875), nLow - nSmall * 1.5;
                label(i == 1 and "Your Brace" or "Choice", x, y - 18, "Gold", oBold);
                pair(sZone..v.Seat:sub(-1), x, y);
            end
        end
        local sHand = v.Seat.." hand";
        for i = 1, #z[sHand] do
            local nOffset = i - (#z[sHand] + 1) / 2;
            card(sHand, i, w / 2 + nOffset * nLarge * .76, nLow - nLarge * 1.45 + nOffset^2 * 3, nLarge);
        end
        local sStatus = v.Actor.."  /  "..(v.Phase == "Other" and "Nice or Nasty" or v.Phase);
        if (v.Phase == "Table") then sStatus = v.Seat.."  /  "..v.Deck; end
        if (tSelected) then sStatus = tSelected.Card.Name.."  /  "..tSelected.Card.Type; end
        if (tSelected and tSelected.Card.Type == "Chase") then sStatus = "Choose a Bun in either Brace"; end
        box(-4, h - 45, w + 8, 52, "Ink");
        label(sHint or sStatus, (w - 405) / 2, h - 23, sHint and "Gold" or "Mint", oBold);
        for i, sAction in ipairs({"Draw", "Play", "Discard", "Pass"}) do
            button(sAction, sAction, w - 408 + (i - 1) * 101, h - 39, 94,
                (sAction == "Play" and tSelected ~= nil) or (sAction == "Pass" and v.Phase ~= "Table" and v.Actor == v.Seat));
        end
        if (tHover and tHover.Card and (tHover.Card.ID or tHover.Card.Inspect)) then
            local a = floor(math.min(w * .34, (h - 130) * 11 / 15));
            local x = tHover.X + tHover.W / 2 < w / 2 and w - a - 32 or 32;
            local y = floor((h - a * 15 / 11) / 2);
            box(x - 3, y - 3, a + 6, a * 15 / 11 + 6, "Gold");
            image(tHover.Card.Inspect or tHover.Card.Image, x, y, a);
        end
    end
    oPanel:Connect(wx.wxEVT_PAINT, function()
        local dc = wx.wxAutoBufferedPaintDC(oPanel);
        local size = oPanel:GetClientSize();
        Page.paint(dc, size:GetWidth(), size:GetHeight());
        dc:delete();
    end);
    oPanel:Connect(wx.wxEVT_SIZE, function(e) clearCache(); oPanel:Refresh(false); e:Skip(); end);
    oPanel:Connect(wx.wxEVT_MOTION, function(e)
        local r = hit(e:GetX(), e:GetY());
        if ((r and r.Card) ~= (tHover and tHover.Card)) then tHover = r; oPanel:Refresh(false); end
    end);
    oPanel:Connect(wx.wxEVT_LEAVE_WINDOW, function() tHover = nil; oPanel:Refresh(false); end);
    oPanel:Connect(wx.wxEVT_LEFT_DOWN, function(e) Page.click(e:GetX(), e:GetY()); end);
    oPanel:Connect(wx.wxEVT_RIGHT_DOWN, resetView);
    oPanel:Connect(oTimer:GetId(), wx.wxEVT_TIMER, function()
        nStep = nStep + 1;
        if (nStep >= 12) then oTimer:Stop(); tFrom = {}; end
        oPanel:Refresh(false);
    end);
    function Page.dispose()
        if (bClosed) then return; end
        bClosed = true;
        oTimer:Stop();
        clearCache();
        fRelease();
        for _, tColor in pairs(tColors) do
            tColor.Brush:delete(); tColor.Pen:delete(); tColor.Color:delete();
        end
        oText:delete(); oTitle:delete(); oBold:delete();
    end
    oFrame:Centre();
    return Page;
end;
