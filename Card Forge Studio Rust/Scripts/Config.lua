-- Retained settings snapshots use the existing INI parser. Writers retain their
-- existing transactional paths; refresh publishes a complete replacement reader.
local Config = {};
local tFiles = {};
local oAppWatch;

local function key(pFile)
    local sPath = io.normalizepath(pFile):gsub("\\", "/");
    return package.config:sub(1, 1) == "\\" and sPath:lower() or sPath;
end

--[[!
@fqxn CFS.Modules.Config.Get
@desc Returns a retained read-only settings object. Repeated reads use memory; Refresh replaces its snapshot without replacing the public object.
!]]
function Config.Get(pFile)
    assert(rawtype(pFile) == "string" and pFile ~= "", "Settings path must be nonempty.");
    local sKey = key(pFile);
    local tFile = tFiles[sKey];
    if (not tFile) then
        tFile = {path = pFile, reader = INIFile.CreateReader(pFile, true), listeners = {}};
        tFile.object = {
            GetValue = function(...) return tFile.reader.GetValue(...); end,
            GetValueNames = function(...) return tFile.reader.GetValueNames(...); end,
            GetSectionNames = function(...) return tFile.reader.GetSectionNames(...); end,
        };
        tFiles[sKey] = tFile;
    end
    return tFile.object;
end

--[[!
@fqxn CFS.Modules.Config.Refresh
@desc Atomically refreshes a retained settings object after a successful save or watched-file change, then notifies its consumers. Unrequested files stay unloaded.
!]]
function Config.Refresh(pFile)
    if (not pFile or pFile == "") then return; end
    local tFile = tFiles[key(pFile)];
    if (not tFile) then return; end
    local oReader = INIFile.CreateReader(pFile, true);
    tFile.reader = oReader;
    for _, fChanged in ipairs(tFile.listeners) do fChanged(tFile.object); end
end

function Config.Subscribe(pFile, fChanged)
    Config.Get(pFile);
    local tFile = tFiles[key(pFile)];
    tFile.listeners[#tFile.listeners + 1] = fChanged;
end

function Config.Release(pFile)
    if (pFile and pFile ~= "") then tFiles[key(pFile)] = nil; end
end

-- Application settings are outside the game watch scope. Active card-set Info.ini
-- continues to use ProcSys's existing watcher, without a duplicate file timer.
function Config.Start()
    if (oAppWatch) then return; end
    local pFile = io.normalizepath(FS.AppCFG):gsub("\\", "/");
    local pFolder = assert(pFile:match("^(.*)/[^/]+$"));
    local sKey = key(pFile);
    oAppWatch = CFS.LiveFolderRepo();
    oAppWatch.Add("application-settings", pFolder, PROCSYS_LIVE_FILE_REPO_TIMER_INTERVAL, {
        IncludeDirectories = false, WatchFiles = true,
        Filter = function(pPath) return key(pPath) == sKey; end,
        OnFileChanged = function() Config.Refresh(FS.AppCFG); end,
    }, function() Config.Refresh(FS.AppCFG); end);
    oAppWatch.StartAll();
end

function Config.Stop()
    if (oAppWatch) then oAppWatch.Reset(); oAppWatch = nil; end

end

return Config;