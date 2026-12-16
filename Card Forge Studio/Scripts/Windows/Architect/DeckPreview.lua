--[[!
@fqxn CFS.Windows.Architect.DeckPreview
@desc Keeps one temporary build per placed recipe. Render both sides in a separate Studio CLI process so the editor keeps its current card set.
!]]
local wx = require("wx");
local Decks = require("Architect.Decks");
local Preview = {};
local tRunning = {};

--[[!
@fqxn CFS.Windows.Architect.DeckPreview.cut
@desc Applies only the profile trim to a scaled copy of the face. The safe area, game data and source alpha remain independent.
!]]
function Preview.cut(image, p)
    local w,h = image:GetWidth(),image:GetHeight();
    local mask = wx.wxBitmap(w,h);
    local dc = wx.wxMemoryDC();
    dc:SelectObject(mask);
    local black = wx.wxBrush(wx.wxColour(0,0,0));
    local white = wx.wxBrush(wx.wxColour(255,255,255));
    dc:SetBackground(black);
    dc:Clear();
    local gc = wx.wxGraphicsContext.Create(dc);
    gc:Scale(w/p.Image.Width,h/p.Image.Height);
    local path = gc:CreatePath();
    for _, c in ipairs(p.Trim) do
        if (c[1] == "M") then path:MoveToPoint(c[2],c[3]);
        elseif (c[1] == "L") then path:AddLineToPoint(c[2],c[3]);
        elseif (c[1] == "C") then path:AddCurveToPoint(table.unpack(c,2,7));
        elseif (c[1] == "Z") then path:CloseSubpath();
        elseif (c[1] == "R") then path:AddRoundedRectangle(table.unpack(c,2,6));
        elseif (c[1] == "E") then path:AddEllipse(table.unpack(c,2,5)); end
    end
    gc:SetBrush(white);
    gc:FillPath(path,wx.wxODDEVEN_RULE);
    path:delete();
    gc:delete();
    dc:SelectObject(wx.wxNullBitmap);
    dc:delete();
    black:delete();
    white:delete();
    local pixels = mask:ConvertToImage();
    mask:delete();
    if (not image:HasAlpha()) then image:InitAlpha(); end
    for y=0,h-1 do
        for x=0,w-1 do
            local n = pixels:GetRed(x,y);
            if (n < 255) then image:SetAlpha(x,y,math.floor(image:GetAlpha(x,y)*n/255+0.5)); end
        end
    end
    pixels:delete();
end

--[[!
@fqxn CFS.Windows.Architect.DeckPreview.create
@desc Opens a window-local queue. Only the current job can continue after the window closes.
!]]
function Preview.create(tLayout, fRefresh)
    local tCache, tQueue = {}, {};
    local oEvents = wx.wxEvtHandler();
    local nID = wx.wxNewId();
    local tActive, bClosed;
    local start;

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.finish
    @desc Loads face images and removes only this job's temporary output before starting the next render.
    !]]
    local function finish(bOK)
        local t = tActive;
        if (t.process) then t.process:delete(); t.process = nil; end
        if (t.path and wx.wxDirExists(t.path)) then
            local o = wx.wxDir(t.path);
            local b, s = o:GetFirst("",wx.wxDIR_FILES);
            local tFiles = {};
            while (b) do
                tFiles[#tFiles+1] = s;
                b, s = o:GetNext();
            end
            o:delete();
            for _, sName in ipairs(tFiles) do
                local sFace = sName:match("_(%a+)%.png$");
                local p = t.path.."/"..sName;
                if (sFace == "front" or sFace == "back") then
                    if (bOK and not bClosed) then
                        local oImage = wx.wxImage(p,wx.wxBITMAP_TYPE_PNG);
                        if (oImage:IsOk()) then t[sFace] = oImage; else oImage:delete(); end
                    end
                    wx.wxRemoveFile(p);
                end
            end
            wx.wxRmdir(t.path);
        end
        t.pending = false;
        tRunning[oEvents] = nil;
        tActive = nil;
        if (not bClosed) then fRefresh(); start(); end
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.completed
    @desc Accepts only successful renders from this queue.
    !]]
    local function completed(oEvent)
        finish(oEvent:GetExitCode() == 0);
    end
    oEvents:Connect(nID, wx.wxEVT_END_PROCESS, completed);

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.launch
    @desc Finds the saved row for the CoG top card and requests an isolated two-face export.
    !]]
    local function launch(t)
        local pCLI;
        for _, s in ipairs({"WIN/cfs.exe","MAC/cfs","LINUX/cfs"}) do
            local p = APP_PATH.."/CLI/"..s;
            if (wx.wxFileExists(p) and ((package.config:sub(1,1) == "\\") == (s == "WIN/cfs.exe"))) then
                pCLI = p;
                break;
            end
        end
        assert(pCLI,"CLI unavailable.");
        local tCatalog = Decks.catalog();
        local oDeck, tSources = Decks.build(t.recipe,tCatalog);
        local tSource = assert(tSources[oDeck.peek()]);
        local nRow;
        for i, tRow in ipairs(tCatalog[tSource.set].rows) do
            if (tRow == tSource.row) then nRow = i; break; end
        end
        local pGame = FS.Game.GetRoot(ProcSys.GetActiveGame().GetUUID());
        assert(nRow and tSource.set:match("^[%x%-]+$") and not (pCLI..pGame):find('["%c]'));
        local file = wx.wxFile();
        local marker = wx.wxFileName.CreateTempFileName("cfs-preview-",file);
        file:Close();
        assert(marker and marker ~= "");
        wx.wxRemoveFile(marker);
        local path = marker:gsub("\\","/")..".dir";
        assert(not path:find('["%c]') and wx.wxMkdir(path));
        t.path = path;
        t.process = wx.wxProcess(oEvents,nID);
        local sCommand = string.format('"%s" export --game "%s" --set %s --row %d --format png --face both --out "%s"',
            pCLI,pGame,tSource.set,nRow,path);
        local nFlags = wx.wxEXEC_ASYNC;
        if (package.config:sub(1,1) == "\\") then
            -- Bundled wxLua omits wxEXEC_HIDE_CONSOLE (32 in wxWidgets 3.2.11, wx/utils.h).
            nFlags = nFlags + (wx.wxEXEC_HIDE_CONSOLE or 32);
        end
        assert(wx.wxExecute(sCommand,nFlags,t.process) > 0);
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.start
    @desc Serializes renders and skips recipes replaced while waiting.
    !]]
    start = function()
        if (bClosed or tActive) then return; end
        while (#tQueue > 0) do
            local t = table.remove(tQueue,1);
            if (tCache[t.index] == t) then
                tRunning[oEvents] = t;
                tActive = t;
                if (not pcall(launch,t)) then finish(false); end
                return;
            end
        end
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.sync
    @desc Keeps previews stable across repaint, repositioning and changes of orientation.
    !]]
    local function sync()
        for _, i in pairs(tLayout.links) do
            if (not tCache[i] or tCache[i].recipe ~= tLayout.decks[i]) then
                local t = {index=i,recipe=tLayout.decks[i],pending=true};
                tCache[i] = t;
                tQueue[#tQueue+1] = t;
            end
        end
        start();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.paint
    @desc Fits the chosen face inside the placement and reuses the scaled bitmap during moves.
    !]]
    local function paint(oDC,oZone,x,y,w,h)
        local t = tCache[tLayout.links[oZone]];
        if (not t) then return false; end
        if (not Decks.format(t.recipe)) then return false,"Missing profile"; end
        local image = tLayout.display[oZone].up and t.front or t.back;
        if (not image) then return false, t.pending and "Loading..." or "No preview"; end
        local scale = math.min(w/image:GetWidth(),h/image:GetHeight(),2048/math.max(image:GetWidth(),image:GetHeight()));
        local a,b = math.max(1,math.floor(image:GetWidth()*scale)),math.max(1,math.floor(image:GetHeight()*scale));
        if (t.image ~= image or t.w ~= a or t.h ~= b) then
            if (t.bitmap) then t.bitmap:delete(); end
            local scaled = image:Scale(a,b,wx.wxIMAGE_QUALITY_HIGH);
            local format = Decks.format(t.recipe);
            if (format and format.profile) then Preview.cut(scaled,format.profile); end
            t.bitmap = wx.wxBitmap(scaled);
            scaled:delete();
            t.image,t.w,t.h = image,a,b;
        end
        oDC:DrawBitmap(t.bitmap,x+math.floor((w-a)/2),y+math.floor((h-b)/2),true);
        return true;
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.close
    @desc Releases the window callback while allowing active file cleanup.
    !]]
    local function close()
        bClosed = true;
        fRefresh,tCache,tQueue = nil,{}, {};
    end
    return {sync=sync,paint=paint,close=close};
end

return Preview;
