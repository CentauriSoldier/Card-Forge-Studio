--[[!
@fqxn CFS.Windows.Architect.DeckPreview
@desc Keeps one temporary build per placed recipe. Render both sides in a separate Studio CLI process so the editor keeps its current card set.
!]]
local wx = require("wx");
local Decks = require("Architect.Decks");
local Preview = {};
local tRunning = {};

--[[!
@fqxn CFS.Windows.Architect.DeckPreview.builder
@desc Keeps one hidden Forge worker per selected set and eight recently drawn fronts. Only the latest selection can repaint.
!]]
local function builder(fRefresh,bEditor)
    -- Keep viewer-sized images across set switches. Each entry holds both sides.
    local recent,backs = {},{};
    local function entry(set,row)
        for i,v in ipairs(recent) do
            if (v.set==set and v.row==row) then
                table.remove(recent,i);
                recent[#recent+1]=v;
                return v;
            end
        end
        local v={set=set,row=row};
        recent[#recent+1]=v;
        if (#recent>50) then table.remove(recent,1); end
        return v;
    end
    local tSession, tSelected;
    local bClosed = false;

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.builder.stop
    @desc Signals shutdown without blocking the dialog or deleting files still in use.
    !]]
    local function stop()
        local t = tSession;
        if (t) then
            tSession = nil;
            t.timer:Stop();
            if (wx.wxFileExists(t.path.."/open")) then wx.wxRemoveFile(t.path.."/open"); end
        end
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.builder.request
    @desc Publishes one complete row number. Rapid changes replace the waiting selection.
    !]]
    local function request(t)
        if (t.active or not tSelected or not tSelected.pending) then return; end
        local p = t.path.."/next";
        local h = io.open(p,"wb");
        local bOK = h and h:write(tostring(tSelected.row)..(tSelected.side=="back" and " back" or ""));
        if (h) then bOK = h:close() and bOK; end
        if (not bOK or not wx.wxRenameFile(p,t.path.."/request",false)) then
            tSelected.pending = false;
            stop();
            fRefresh();
            return;
        end
        t.active = tSelected;
        t.timer:Start(20);
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.builder.start
    @desc Creates a private session directory and starts the bundled interpreter without showing a console.
    !]]
    local function start(sSet)
        local sGame = ProcSys.GetActiveGame().GetUUID();
        local pGame = FS.Game.GetRoot(sGame);
        local sPlatform = _Bin:match("([^/\\]+)$");
        local pLua = _Bin..(sPlatform == "WIN" and "/lua.exe" or "/lua");
        local pScript = _Scripts.."/Windows/Architect/PreviewWorker.lua";
        assert(wx.wxFileExists(pLua) and wx.wxFileExists(pScript));
        assert(sGame:match("^[%x%-]+$") and sSet:match("^[%x%-]+$"));
        assert(not (pGame..pLua..pScript..APP_PATH):find('["%c]'));
        local oFile = wx.wxFile();
        local pMarker = wx.wxFileName.CreateTempFileName("cfs-builder-",oFile);
        oFile:Close();
        assert(pMarker and pMarker ~= "");
        wx.wxRemoveFile(pMarker);
        local p = pMarker:gsub("\\","/")..".dir";
        assert(not p:find('["%c]') and wx.wxMkdir(p));
        local oEvents = wx.wxEvtHandler();
        local nID = wx.wxNewId();
        local t = {path=p,set=sSet,cache={},order={},timer=wx.wxTimer(oEvents,wx.wxNewId())};
        t.process = wx.wxProcess(oEvents,nID);

        --[[!
        @fqxn CFS.Windows.Architect.DeckPreview.builder.finish
        @desc Releases only the private directory created for this worker after the process exits.
        !]]
        local function finish()
            t.timer:Stop();
            t.process:delete();
            tRunning[oEvents] = nil;
            wx.wxFileName.Rmdir(p,wx.wxRMDIR_RECURSIVE or 2);
            if (tSession == t) then
                tSession = nil;
                if (tSelected) then tSelected.pending = false; end
                if (not bClosed) then fRefresh(); end
            end
        end

        --[[!
        @fqxn CFS.Windows.Architect.DeckPreview.builder.receive
        @desc Collects a completed front, limits retained images and starts the newest pending request.
        !]]
        local function receive()
            if (tSession ~= t or not t.active) then return; end
            local pImage = p.."/ready.png";
            local v = t.active;
            if (wx.wxFileExists(pImage)) then
                local image = wx.wxImage(pImage,wx.wxBITMAP_TYPE_PNG);
                wx.wxRemoveFile(pImage);
                if (image:IsOk()) then
                    if (bEditor) then
                        local w,h=image:GetWidth(),image:GetHeight();
                        local scale=512/math.max(w,h);
                        if (scale<1) then
                            local small=image:Scale(math.max(1,math.floor(w*scale+.5)),math.max(1,math.floor(h*scale+.5)),wx.wxIMAGE_QUALITY_HIGH);
                            image:delete();
                            image=small;
                        end
                        v[v.side]=image;
                    else
                        v.front = image;
                        t.cache[v.row] = v;
                        t.order[#t.order+1] = v.row;
                        if (#t.order > 8) then t.cache[table.remove(t.order,1)] = nil; end
                    end
                else
                    image:delete();
                end
            elseif (wx.wxFileExists(p.."/failed")) then
                wx.wxRemoveFile(p.."/failed");
            else
                return;
            end
            t.timer:Stop();
            t.active,v.pending = nil,false;
            if (tSelected == v) then fRefresh(); end
            request(t);
        end
        oEvents:Connect(t.timer:GetId(),wx.wxEVT_TIMER,receive);
        oEvents:Connect(nID,wx.wxEVT_END_PROCESS,finish);
        local sCommand = string.format('"%s" "%s" "%s" %s "%s" %s %s "%s" %d',
            pLua,pScript,APP_PATH,sPlatform,pGame,sGame,sSet,p,wx.wxGetProcessId());
        local nFlags = wx.wxEXEC_ASYNC;
        if (sPlatform == "WIN") then nFlags = nFlags+(wx.wxEXEC_HIDE_CONSOLE or 32); end
        local h = io.open(p.."/open","wb");
        if (h) then h:close(); end
        if (not h or wx.wxExecute(sCommand,nFlags,t.process) <= 0) then finish(); return; end
        tRunning[oEvents] = t;
        return t;
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.builder.selectRow
    @desc Resolves identity within the saved set even when two rows have the same name.
    !]]
    local function selectRow(tSet,tRow,bBack)
        if (bClosed) then return; end
        if (tSession and tSession.set ~= tSet.id) then stop(); end
        tSelected = nil;
        if (tRow) then
            if (bEditor) then
                local i;
                for n,v in ipairs(tSet.rows) do if (v==tRow) then i=n; break; end end
                if (not i) then fRefresh(); return; end
                local card=entry(tSet,i);
                local side=bBack and "back" or "front";
                if (bBack) then
                    if (backs[tSet]==nil) then
                        local p=FS.Game.GetRoot(ProcSys.GetActiveGame().GetUUID()).."/CardSets/"..tSet.id.."/Info.ini";
                        local row=tonumber((INIFile.GetValue(p,"Export.PNG","BackRow")));
                        backs[tSet]=INIFile.GetValue(p,"Export.PNG","Backs")~="individual"
                            and (row and tSet.rows[row] and row or 1) or false;
                    end
                    if (backs[tSet]) then
                        i=backs[tSet];
                        for _,v in ipairs(recent) do
                            if (v.set==tSet and v.back and v.back.back) then card.back=v.back; break; end
                        end
                    end
                end
                local active=tSession and tSession.active;
                if (card[side] and card[side][side]) then
                    tSelected=card[side];
                elseif (active and active.row==i and active.side==side) then
                    tSelected=active;
                else
                    tSelected={row=i,side=side,pending=true};
                end
                card[side]=tSelected;
                if (not tSelected.pending) then fRefresh(); return; end
            end
            if (not tSession) then
                local ok,t = pcall(start,tSet.id);
                if (ok) then tSession = t; end
            end
            local t = tSession;
            if (bEditor) then
                if (tSession) then request(tSession); else tSelected.pending=false; end
                fRefresh();
                return;
            end
            tSelected = {pending=false};
            if (t) then
                for i,v in ipairs(tSet.rows) do
                    if (v == tRow) then
                        tSelected = t.cache[i] or (t.active and t.active.row == i and t.active) or {row=i,pending=true};
                        request(t);
                        break;
                    end
                end
            end
        end
        fRefresh();
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.builder.current
    @desc Returns the current front or its pending state to the shared painter.
    !]]
    local function current()
        return tSelected;
    end

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.builder.close
    @desc Detaches the UI before stopping a pending render.
    !]]
    local function close()
        bClosed,tSelected,fRefresh = true,nil,nil;
        recent,backs={},{};
        stop();
    end
    return {selectRow=selectRow,current=current,close=close};
end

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
    -- Grayscale RGB mask. Extract one channel in bulk instead of crossing
    -- the wxLua boundary for every pixel of a print-resolution card.
    local coverage = pixels:GetData():gsub("(.)..","%1");
    pixels:delete();
    if (image:HasAlpha()) then
        local alpha = image:GetAlpha();
        if (alpha:find("[^\255]")) then
            local parts,first = {},1;
            for i in coverage:gmatch("()[^\255]") do
                parts[#parts+1] = alpha:sub(first,i-1);
                parts[#parts+1] = string.char(math.floor(alpha:byte(i)*coverage:byte(i)/255+.5));
                first = i+1;
            end
            parts[#parts+1] = alpha:sub(first);
            coverage = table.concat(parts);
        end
    end
    image:SetAlpha(coverage);
end

--[[!
@fqxn CFS.Windows.Architect.DeckPreview.create
@desc Opens a window-local queue. Only the current job can continue after the window closes.
!]]
function Preview.create(tLayout, fRefresh, bEditor)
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
        local tCatalog = tLayout.session.catalog;
        local tSource = t.source;
        if (not tSource) then
            local oDeck,tSources = Decks.build(t.recipe,tCatalog);
            tSource = assert(tSources[oDeck.peek()]);
        end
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

    local tBuilder = not tLayout and builder(fRefresh,bEditor);

    --[[!
    @fqxn CFS.Windows.Architect.DeckPreview.paint
    @desc Fits the chosen face inside the placement and reuses the scaled bitmap during moves.
    !]]
    local function paint(oDC,oZone,x,y,w,h,bBack)
        local t = tBuilder and tBuilder.current() or (tLayout and tCache[oZone and tLayout.links[oZone] or 0]);
        if (not t) then return false; end
        if (t.recipe and not Decks.format(t.recipe)) then return false,"Missing profile"; end
        local image = t.front;
        if (bBack or tLayout and oZone and not tLayout.display[oZone].up) then image = t.back; end
        if (not image) then return false, t.pending and "Loading..." or "No preview"; end
        local scale = math.min(w/image:GetWidth(),h/image:GetHeight(),2048/math.max(image:GetWidth(),image:GetHeight()));
        local a,b = math.max(1,math.floor(image:GetWidth()*scale)),math.max(1,math.floor(image:GetHeight()*scale));
        if (t.image ~= image or t.w ~= a or t.h ~= b) then
            if (t.bitmap) then t.bitmap:delete(); end
            local scaled = image:Scale(a,b,wx.wxIMAGE_QUALITY_HIGH);
            local format = t.recipe and Decks.format(t.recipe);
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
    if (tBuilder) then
        tBuilder.paint = paint;
        return tBuilder;
    end
    local function selectRow(set,row)
        local t = {index=0,source={set=set.id,row=row},pending=true};
        tQueue,tCache[0] = {t},t;
        start();
    end
    return {sync=sync,paint=paint,close=close,selectRow=selectRow};
end

return Preview;
