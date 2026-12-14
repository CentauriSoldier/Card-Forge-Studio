--[[!
@fqxn CFS.Windows.PrintPreview
@desc Render sample artwork with the selected profile independently of the active card dimensions.
!]]
local wx = require("wx");
local Catalog = require("PrintOverlays");
local PrintPreview = {};
local _tRows = {"Upload", "Cut", "Safe", "Bleed L / T", "Bleed R / B", "Margin L / T", "Margin R / B"};
local _tColors = {"#40536B", "#BF3441", "#00669A", "#BF3441", "#BF3441", "#946000", "#946000"};

local function pixelNumber(nLength)
    return (string.format("%.2f", nLength):gsub("%.?0+$", ""));
end

local function pixels(nLength)
    return pixelNumber(nLength).." px";
end

--[[!
@fqxn CFS.Windows.PrintPreview.Functions.drawMeasurements
@desc Draw dimension lines on the displayed card. Only the line positions scale with the bitmap. Values use source pixels.
@param any oDC Forge paint context.
@param table tProfile Matching print profile.
@param table tView Displayed bitmap rectangle.
@param any oFont Canvas font.
@param table|nil tUnits Enabled Forge label units. Omission shows all three.
@param table|nil tLayers Visible Forge layers. Omission shows all rulers.
!]]
function PrintPreview.drawMeasurements(oDC, tProfile, tView, oFont, tUnits, tLayers)
    local tRows = {"Bleed", "Cut", "Safe", "Bleed", "Bleed", "Safe", "Safe"};
    tUnits = tUnits or {Pixels = true, Inches = true, Millimeters = true};
    if (not (tUnits.Pixels or tUnits.Inches or tUnits.Millimeters)) then return; end
    local tAxes = Catalog.measure(tProfile);
    local oText = wx.wxFont(oFont);
    oText:SetPixelSize(wx.wxSize(0, 12));
    local oGC = assert(wx.wxGraphicsContext.Create(oDC));
    local bOK, sError = xpcall(function()
        oGC:Translate(tView.x, tView.y);
        local nScale = math.min(1, tView.width / 650, tView.height / 650);
        oGC:Scale(nScale, nScale);
        local nWidth, nHeight = tView.width / nScale, tView.height / nScale;
        oGC:SetBrush(wx.wxWHITE_BRUSH);
        local tLabels = {};
        for nAxis, tSpans in ipairs(tAxes) do
            local bVertical = nAxis == 2;
            local nLength = bVertical and nHeight or nWidth;
            local nRatio = nLength / tSpans[1][2];
            local function line(nStart, nOffset, nEnd, nOther)
                if (bVertical) then
                    oGC:StrokeLine(nWidth - nOffset, nStart, nWidth - nOther, nEnd);
                else
                    oGC:StrokeLine(nStart, nOffset, nEnd, nOther);
                end
            end
            local function drawSpan(nIndex, tSpan)
                if (tLayers and not tLayers[tRows[nIndex]]) then return; end
                local nStart, nEnd = tSpan[1] * nRatio, tSpan[2] * nRatio;
                local nOffset = 14 + (nIndex - 1) * 23;
                local nCenter = (nStart + nEnd) / 2;
                local sName = _tRows[nIndex];
                if (nIndex > 3) then
                    nOffset = (bVertical and nWidth or nHeight) - (nIndex <= 5 and 15 or 38);
                    nCenter = nIndex % 2 == 0 and 192 or nLength - 192;
                    sName = nIndex <= 5 and "Bleed" or "Margin";
                    if (bVertical) then
                        nCenter = nCenter + (nIndex % 2 == 0 and 1 or -1) * (nIndex <= 5 and 13 or -13);
                    end
                elseif (bVertical) then
                    nCenter = nCenter + (nIndex - 2) * 26;
                end
                local oColor = wx.wxColour(_tColors[nIndex]);
                for _, nStroke in ipairs({3, 1}) do
                    oGC:SetPen(wx.wxPen(nStroke == 3 and wx.wxColour("#FFFFFF") or oColor, nStroke, wx.wxPENSTYLE_SOLID));
                    line(math.min(nStart, nCenter), nOffset, math.max(nEnd, nCenter), nOffset);
                    for _, nEdge in ipairs({nStart, nEnd}) do
                        line(nEdge, nOffset - 6, nEdge, nOffset + 6);
                    end
                end
                local nPixels = tSpan[2] - tSpan[1];
                local nInches = nPixels / tProfile.DPI;
                local tValues = {};
                if (tUnits.Pixels) then tValues[#tValues + 1] = pixels(nPixels); end
                if (tUnits.Inches) then tValues[#tValues + 1] = string.format("%.3f in", nInches); end
                if (tUnits.Millimeters) then tValues[#tValues + 1] = string.format("%.3f mm", nInches * 25.4 + 1e-10); end
                local sText = sName.."   "..table.concat(tValues, "  |  ");
                oGC:SetFont(oText, oColor);
                local nW, nH = oGC:GetTextExtent(sText);
                local nX = nCenter - nW / 2;
                if (bVertical) then
                    nX = nWidth - nOffset - (nIndex <= 3 and nW + 6 or -6);
                end
                tLabels[#tLabels + 1] = {x = nX, y = bVertical and nCenter or nOffset, w = nW, h = nH, text = sText, color = oColor};
            end
            for nIndex, tSpan in ipairs(tSpans) do drawSpan(nIndex, tSpan); end
        end
        -- Draw upright labels after both sets of rulers so lines cannot cross the text.
        for _, tLabel in ipairs(tLabels) do
            oGC:SetPen(wx.wxPen(tLabel.color, 1, wx.wxPENSTYLE_SOLID));
            oGC:SetFont(oText, tLabel.color);
            oGC:DrawRoundedRectangle(tLabel.x - 6, tLabel.y - 10, tLabel.w + 12, 20, 4);
            oGC:DrawText(tLabel.text, tLabel.x, tLabel.y - tLabel.h / 2);
        end
    end, debug.traceback);
    oGC:delete();
    oText:delete();
    if (not bOK) then error(sError, 0); end
end

--[[!
@fqxn CFS.Windows.PrintPreview.Functions.render
@desc Draw a scaled proof and optional dimension rulers. The selected row determines which two spans the rulers mark.
@param table tProfile Validated print profile.
@param boolean bMeasure Show rulers and measurements.
@param number nRow Selected measurement.
@param any oFont Native UI font.
@param table tCache Sample images owned by this dialog.
@param number|nil nPanelWidth Available preview width.
@param number|nil nPanelHeight Available preview height.
@return any oBitmap Preview bitmap.
!]]
function PrintPreview.render(tProfile, bMeasure, nRow, oFont, tCache, nPanelWidth, nPanelHeight)
    local nWidth, nHeight = tProfile.Image.Width, tProfile.Image.Height;
    local sSample = tProfile.ID:gsub("%.[Ll][Uu][Aa]$", ".png");
    local pFile = FS.PrintProfileSamples.."/"..sSample;
    if (not wx.wxFileExists(pFile)) then pFile = false; end
    if (pFile and tCache.file ~= pFile) then
        local oImage = wx.wxImage(pFile, wx.wxBITMAP_TYPE_PNG);
        assert(oImage:IsOk(), "Cannot open sample artwork.");
        if (tCache.image) then tCache.image:delete(); end
        tCache.file, tCache.image = pFile, oImage;
    end
    nPanelWidth, nPanelHeight = math.max(456, nPanelWidth or 456), math.max(404, nPanelHeight or 404);
    local nHeader = 60;
    local nRuler = nPanelHeight - 186;
    local nRightBox = nPanelWidth - 42;
    local nAreaHeight = (bMeasure and nRuler - 5 or nPanelHeight) - nHeader;
    local nScale = math.min((nPanelWidth - (bMeasure and 174 or 22)) / nWidth, (nAreaHeight - 16) / nHeight);
    local nW, nH = math.max(1, math.floor(nWidth * nScale + 0.5)), math.max(1, math.floor(nHeight * nScale + 0.5));
    local nX = math.floor((nPanelWidth - (bMeasure and 16 or 0) - nW) / 2);
    local nY = nHeader + math.floor((nAreaHeight - nH) / 2);
    local oBitmap = wx.wxBitmap(nPanelWidth, nPanelHeight, 24);
    local oDC = wx.wxMemoryDC();
    oDC:SelectObject(oBitmap);
    local oGC;
    local bOK, sError = xpcall(function()
        oDC:SetBackground(wx.wxWHITE_BRUSH);
        oDC:Clear();
        if (pFile) then
            local oScaled = tCache.image:Scale(nW, nH, wx.wxIMAGE_QUALITY_HIGH);
            local oCard = wx.wxBitmap(oScaled);
            oDC:DrawBitmap(oCard, nX, nY, true);
            oCard:delete();
            oScaled:delete();
        else
            oDC:SetPen(wx.wxTRANSPARENT_PEN);
            oDC:SetBrush(wx.wxBrush(wx.wxColour("#DDE4EA")));
            oDC:DrawRectangle(nX, nY, nW, nH);
        end
        assert(require("Forge").DrawOverlay(oDC, tProfile, {x = nX, y = nY, width = nW, height = nH}, nWidth, nHeight, bMeasure and 65 or 100));
        local tAxes = Catalog.measure(tProfile);
        local oText = wx.wxFont(oFont);
        oText:SetPixelSize(wx.wxSize(0, 12));
        oGC = assert(wx.wxGraphicsContext.Create(oDC));
        local sInk = _tColors[nRow];
        local function label(sText, nLeft, nCenter, sColor, bCenter)
            oGC:SetFont(oText, wx.wxColour(sColor));
            local nTextWidth, nTextHeight = oGC:GetTextExtent(sText);
            oGC:DrawText(sText, nLeft - (bCenter and nTextWidth / 2 or 0), nCenter - nTextHeight / 2);
        end
        local nTableX = math.floor((nPanelWidth - 456) / 2);
        oGC:SetPen(wx.wxTRANSPARENT_PEN);
        oGC:SetBrush(wx.wxBrush(wx.wxColour("#F2F5F8")));
        oGC:DrawRectangle(nTableX, 19, 456, 19);
        label("Size (W x H)", nTableX + 7, 10, "#354860");
        label("Pixels", nTableX + 116, 10, "#354860");
        label("Inches", nTableX + 237, 10, "#354860");
        label("mm", nTableX + 338, 10, "#354860");
        local function sizeLabel(sTitle, nIndex, nCenter)
            local nW = tAxes[1][nIndex][2] - tAxes[1][nIndex][1];
            local nH = tAxes[2][nIndex][2] - tAxes[2][nIndex][1];
            local nInW, nInH = nW / tProfile.DPI, nH / tProfile.DPI;
            label(sTitle, nTableX + 7, nCenter, "#213850");
            label(pixelNumber(nW).." x "..pixelNumber(nH), nTableX + 116, nCenter, "#213850");
            label(string.format("%.3f x %.3f", nInW, nInH), nTableX + 237, nCenter, "#213850");
            label(string.format("%.3f x %.3f", nInW * 25.4 + 1e-10, nInH * 25.4 + 1e-10), nTableX + 338, nCenter, "#213850");
        end
        sizeLabel("Finished card size", 2, 29);
        sizeLabel("Upload size", 1, 48);
        if (not bMeasure) then return; end
        local function box(nLeft, nCenter, sText)
            oGC:SetBrush(wx.wxWHITE_BRUSH);
            oGC:DrawRoundedRectangle(nLeft - 39, nCenter - 9, 78, 18, 3);
            label(sText, nLeft, nCenter, sInk, true);
        end
        local tX, tY = tAxes[1][nRow], tAxes[2][nRow];
        local nLeft, nRight = nX + tX[1] * nW / nWidth, nX + tX[2] * nW / nWidth;
        local nTop, nBottom = nY + tY[1] * nH / nHeight, nY + tY[2] * nH / nHeight;
        -- Project the ruler endpoints across the sample, including curved profiles.
        local oInk = wx.wxColour(sInk);
        oGC:SetPen(wx.wxTRANSPARENT_PEN);
        oGC:SetBrush(wx.wxBrush(wx.wxColour(oInk:Red(), oInk:Green(), oInk:Blue(), nRow <= 3 and 22 or 72)));
        if (nRow <= 3) then
            oGC:DrawRectangle(nLeft, nTop, nRight - nLeft, nBottom - nTop);
        else
            oGC:DrawRectangle(nLeft, nY, nRight - nLeft, nH);
            oGC:DrawRectangle(nX, nTop, nW, nBottom - nTop);
        end
        for _, nStroke in ipairs({3, 1}) do
            oGC:SetPen(wx.wxPen(nStroke == 3 and wx.wxColour(255, 255, 255, 205) or oInk, nStroke, wx.wxPENSTYLE_SOLID));
            for _, nEdge in ipairs({nLeft, nRight}) do
                for nPos = nY + nH, nY, -10 do
                    oGC:StrokeLine(nEdge, nPos, nEdge, math.max(nY, nPos - 6));
                end
            end
            for _, nEdge in ipairs({nTop, nBottom}) do
                for nPos = nX + nW, nX, -10 do
                    oGC:StrokeLine(nPos, nEdge, math.max(nX, nPos - 6), nEdge);
                end
            end
        end
        local nGuide = nX + nW + 9;
        oGC:StrokeLine(nLeft, nRuler, nRight, nRuler);
        for _, nEdge in ipairs({nLeft, nRight}) do oGC:StrokeLine(nEdge, nY + nH, nEdge, nRuler + 6); end
        oGC:StrokeLine(nGuide, nTop, nGuide, nBottom);
        for _, nEdge in ipairs({nTop, nBottom}) do oGC:StrokeLine(nX + nW, nEdge, nGuide + 6, nEdge); end
        local nMiddle = (nLeft + nRight) / 2;
        local nLabel = math.abs(nRight - nLeft) < 84 and (nMiddle < nPanelWidth / 2 and nRight + 48 or nLeft - 48) or nMiddle;
        oGC:StrokeLine(nMiddle, nRuler, nLabel, nRuler);
        box(nLabel, nRuler, pixels(tX[2] - tX[1]));
        oGC:StrokeLine(nGuide, (nTop + nBottom) / 2, nRightBox, (nTop + nBottom) / 2);
        box(nRightBox, math.max(10, (nTop + nBottom) / 2), pixels(tY[2] - tY[1]));
        oGC:SetPen(wx.wxTRANSPARENT_PEN);
        oGC:Translate(math.floor((nPanelWidth - 456) / 2), nPanelHeight - 404);
        label(tostring(tProfile.DPI).." dpi", 7, 240, "#354860");
        label("Horizontal", 168, 240, "#354860", true);
        label("Vertical", 359, 240, "#354860", true);
        label("Section", 7, 259, "#354860");
        for _, nLeft in ipairs({82, 272}) do
            label("Pixels", nLeft, 259, "#354860");
            label("Inches", nLeft + 64, 259, "#354860");
            label("mm", nLeft + 125, 259, "#354860");
        end
        for nIndex, sName in ipairs(_tRows) do
            local nCenter = 278 + (nIndex - 1) * 19;
            oGC:SetBrush(wx.wxBrush(wx.wxColour(nRow == nIndex and "#DCEBFA" or nIndex % 2 == 0 and "#F2F5F8" or "#FFFFFF")));
            oGC:DrawRectangle(0, nCenter - 9, 456, 19);
            label(sName, 7, nCenter, _tColors[nIndex]);
            for nAxis, tSpans in ipairs(tAxes) do
                local nLeft = nAxis == 1 and 82 or 272;
                local nLength = tSpans[nIndex][2] - tSpans[nIndex][1];
                local nInches = nLength / tProfile.DPI;
                label(pixelNumber(nLength), nLeft, nCenter, "#213850");
                label(string.format("%.3f", nInches), nLeft + 64, nCenter, "#213850");
                label(string.format("%.3f", nInches * 25.4 + 1e-10), nLeft + 125, nCenter, "#213850");
            end
        end
    end, debug.traceback);
    if (oGC) then oGC:delete(); end
    oDC:SelectObject(wx.wxNullBitmap);
    oDC:delete();
    if (not bOK) then oBitmap:delete(); error(sError, 0); end
    return oBitmap;
end

return PrintPreview;
