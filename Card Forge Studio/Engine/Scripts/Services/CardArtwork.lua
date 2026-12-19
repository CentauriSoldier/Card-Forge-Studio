--[[!
@fqxn CardForgeEngine.Services.CardArtwork
@desc Prioritize visible faces over local test look-ahead. Keep images in GPU memory
    for this page only. Never export an entire deck to display one card.
!]]
local wx = require("wx");
local CardArtwork = {};
local prepared;

function CardArtwork.attach(token,pid)
    if (type(token)~="string" or not string.isuuid(token) or not pid or pid<=0 or pid%1~=0) then return; end
    local path = wx.wxFileName.GetTempDir().."/cfe-setup-"..token;
    if (wx.wxFileExists(path.."/open") and wx.wxProcess.Exists(pid)) then
        prepared = {pid=pid,path=path,external=true};
    end
end

local function claim(job)
    local worker = prepared;
    prepared = nil;
    if (not worker or not wx.wxProcess.Exists(worker.pid)) then return; end
    local path = worker.path;
    if (not wx.wxFileExists(path.."/open")) then return; end
    if (wx.wxFileExists(path.."/bind")) then
        local input = io.open(path.."/bind","rb");
        if (not input) then return; end
        local set,canvas,parent = input:read("l","l","l");
        input:close();
        if (set==job.set and canvas==job.canvas and tonumber(parent)==wx.wxGetProcessId()) then
            return worker;
        end
        wx.wxRemoveFile(path.."/open");
        return;
    end
    local file = io.open(path.."/binding","wb");
    if (not file) then return; end
    local wrote = file:write(job.set,"\n",job.canvas,"\n",wx.wxGetProcessId(),"\n");
    if (file:close() and wrote and wx.wxRenameFile(path.."/binding",path.."/bind",false)) then
        return worker;
    end
end

function CardArtwork.create(pRoot,upload,refresh,panel)
    local timer = wx.wxTimer(panel,wx.wxNewId());
    local cache,queue = {},{};
    local pending = {};
    local active,closed,onDrained,deadline;
    local start;
    local workers = {};
    local function finish(success,reason)
        local job = active;
        active = nil;
        timer:Stop();
        if (not job.warm) then
            refresh(not success and (reason or "Card image unavailable. Check the saved set.") or nil);
        elseif (not success) then
            cache[job.key] = nil;
        end
        start();
    end

    -- Only remove directories allocated by this page after their worker exits.
    local function collect()
        for id,worker in pairs(workers) do
            if (not worker.pid or not wx.wxProcess.Exists(worker.pid)) then
                if (not worker.external) then wx.wxFileName.Rmdir(worker.path,wx.wxRMDIR_RECURSIVE or 2); end
                workers[id] = nil;
            end
        end
        return not next(workers);
    end

    local function receive()
        local path = active.worker.path;
        local ready = path.."/ready.png";
        if (wx.wxFileExists(ready)) then
            local image = wx.wxImage(ready,wx.wxBITMAP_TYPE_PNG);
            assert(wx.wxRemoveFile(ready));
            local ok,reason = false,nil;
            if (image:IsOk()) then ok,reason = pcall(upload,active.key,image); end
            image:delete();
            active.loaded = ok;
            finish(ok,reason);
        elseif (wx.wxFileExists(path.."/failed")) then
            assert(wx.wxRemoveFile(path.."/failed"));
            finish(false);
        elseif (not wx.wxProcess.Exists(active.worker.pid)) then
            collect();
            finish(false,"Studio artwork worker exited.");
        end
    end

    panel:Connect(timer:GetId(),wx.wxEVT_TIMER,function()
        if (closed) then
            if (collect() or os.time()>=deadline) then
                timer:Stop();
                if (onDrained) then
                    local done = onDrained;
                    onDrained = nil;
                    done();
                end
            end
        elseif (active) then
            local ok,err = pcall(receive);
            if (not ok and active) then finish(false,tostring(err)); end
        end
    end);

    local function directory(path)
        local file = wx.wxFileName(path.."/Architect.lua");
        file:Normalize(wx.wxPATH_NORM_DOTS+wx.wxPATH_NORM_ABSOLUTE);
        local dir = file:GetFullPath():gsub("\\","/"):gsub("/Architect%.lua$","");
        file:delete();
        assert(not dir:find('["%c]'));
        return dir;
    end

    local function launch(job)
        collect();
        local worker = workers[job.set] or claim(job);
        if (worker) then workers[job.set] = worker; end
        if (not worker) then
            local studio,game = directory(pRoot.."/.."),directory(job.game);
            local id = game:match("([^/]+)$");
            assert(string.isuuid(id) and string.isuuid(job.set) and job.canvas:match("^#%x%x%x%x%x%x$"));
            local lua = studio.."/Bin/WIN/lua.exe";
            local script = studio.."/Scripts/Windows/Architect/PreviewWorker.lua";
            assert(wx.wxFileExists(lua) and wx.wxFileExists(script),"Studio artwork worker unavailable.");
            local marker = wx.wxFile();
            local path = wx.wxFileName.CreateTempFileName("cfe-card-",marker);
            marker:Close();
            assert(path and path~="" and wx.wxRemoveFile(path));
            path = path:gsub("\\","/")..".dir";
            assert(not path:find('["%c]') and wx.wxMkdir(path));
            worker = {path=path};
            workers[job.set] = worker;
            assert(io.open(path.."/open","wb")):close();
            local command = string.format('"%s" "%s" "%s" WIN "%s" %s %s "%s" %d "%s"',
                lua,script,studio,game,id,job.set,path,wx.wxGetProcessId(),job.canvas);
            local pid = wx.wxExecute(command,wx.wxEXEC_ASYNC+(wx.wxEXEC_HIDE_CONSOLE or 32));
            assert(pid>0,"Cannot start Studio artwork worker.");
            worker.pid = pid;
        end
        job.worker = worker;
        local nextFile = worker.path.."/next";
        local file = assert(io.open(nextFile,"wb"));
        local wrote = file:write(job.row," ",job.face);
        assert(file:close() and wrote and wx.wxRenameFile(nextFile,worker.path.."/request",false));
        timer:Start(16);
    end
    start = function()
        if (active or closed) then return; end
        active = table.remove(queue,1) or table.remove(pending,1);
        if (not active) then return; end
        local ok,err = pcall(launch,active);
        if (not ok) then finish(false,tostring(err)); end
    end
    local function request(card,key,face,warm)
        if (closed or not card.game) then return; end
        local job = cache[key];
        if (job) then
            if (warm or not job.warm or job.loaded) then return; end
            job.warm = false;
            if (job==active) then return; end
            for i,v in ipairs(pending) do
                if (v==job) then table.remove(pending,i); break; end
            end
        else
            job = {game=card.game,set=card.set,row=face=="back" and card.backRow or card.row,
                canvas=card.style.canvas,face=face,key=key,warm=warm};
            cache[key] = job;
        end
        if (warm) then
            pending[#pending+1] = job;
        else
            queue[#queue+1] = job;
            start();
        end
    end
    local function preload(session,seat)
        for _,job in ipairs(pending) do cache[job.key] = nil; end
        pending = {};
        session.preload(seat,function(card,key,face) request(card,key,face,true); end);
        start();
    end
    local function close(done)
        if (closed) then return not onDrained; end
        closed,queue,pending,active = true,{},{},nil;
        timer:Stop();
        if (prepared) then workers.idle,prepared = prepared,nil; end
        for _,worker in pairs(workers) do
            local path = worker.path.."/open";
            if (wx.wxFileExists(path)) then wx.wxRemoveFile(path); end
        end
        if (collect()) then return true; end
        onDrained,deadline = done,os.time()+10;
        timer:Start(30);
        return false;
    end
    return {request=request,preload=preload,close=close};
end

return CardArtwork;
