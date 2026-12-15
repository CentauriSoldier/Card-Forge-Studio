-- Run from dev/CLI with Lua 5.4. No Studio session or project required.
local function run(tArgs, sKeys)
    local tOutput = {};
    local tEnv = setmetatable({
        interactive = sKeys ~= nil,
        print = function(...) tOutput[#tOutput + 1] = table.concat({...}, "\t"); end,
        io = {write = function() end, flush = function() end,
            stderr = {write = function(_, ...) tOutput[#tOutput + 1] = table.concat({...}); end}},
        package = {loaded = {}},
    }, {__index = _G});
    local nIndex = 0;
    tEnv.readKey = function()
        nIndex = nIndex + 1;
        assert(nIndex <= #sKeys, "Missing exit");
        local sKey = sKeys:sub(nIndex, nIndex);
        return ({["^"] = -1, ["~"] = -2, ["<"] = -3, [">"] = -4})[sKey] or sKey:byte();
    end
    local tModules = {["CFSCLI.Export"] = {list = function(_, tGame)
        return {{name = tGame and "Utility" or "Run Bun!", id = "sample"}};
    end, folder = function(tSession, pInput)
        local sFolder = pInput == "." and tSession.folder or pInput;
        return "work/"..sFolder, sFolder;
    end}};
    tEnv.require = function(sName) return assert(tModules[sName]); end
    tModules["CFSCLI.Commands"] = assert(loadfile("src/Commands.lua", "t", tEnv))();
    local nCode = assert(loadfile("src/CLI.lua", "t", tEnv))(".", "WIN", tArgs);
    return nCode, table.concat(tOutput, "\n");
end

local function check(tArgs, sKeys, nExpected, sFind)
    local nCode, sText = run(tArgs, sKeys);
    assert(nCode == nExpected and sText:find(sFind, 1, true), sText);
end

check({"help"}, nil, 0, "games list");
check({"help", "sets", "info"}, nil, 0, "Show card count");
check({"export", "--help"}, nil, 0, "--format");
check({"export", "--format", "csv", "--out", "a", "--face", "back"}, nil, 1, "Invalid face");
check({"export", "--format", "png", "--out", "a", "--row", "0"}, nil, 1, "positive row");
check({"sets", "list"}, nil, 1, "Specify --game");
check({}, "use game R\t\npwd\n^\nexit\n", 0, "work/\n\nwork/");
check({}, "pwd\nhelp^~\nexit\n", 0, "games list");
check({}, "use game R\t\npd<w>\nexit\n", 0, "work");
check({}, "use game R\t\nuse set U\t\nhistory\nexit\n", 0, 'use game "Run Bun!" \nuse set "Utility" ');
check({}, "use game R\t\nhelp \"oops\npwd\nexit\n", 0, "work");
check({}, "he\t\nexit\n", 0, "games list");
check({"ls"}, nil, 1, "No active game");
check({"pwd"}, nil, 1, "No active game");
check({"cd", ".."}, nil, 1, "No active game");
check({}, "use game R\t\nuse set U\t\npwd\nexit\n", 0, "work/CardSets/sample");
check({}, "use game R\t\ncd Scripts\npwd\nexit\n", 0, "work/Scripts");
check({}, "use game R\t\nuse set U\t\nuse game R\t\npwd\nexit\n", 0, "work/\n");
check({"export", "--format", "csv"}, nil, 1, "Specify --game");
check({"help", "export"}, nil, 0, "Optional. Subfolder");
print("20 CLI checks passed.");