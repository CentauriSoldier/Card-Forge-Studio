local Export = require("CFSCLI.Export");
local Commands = {version = "v0.1"};

local function check(vValue, sMessage)
    if (not vValue) then error(sMessage, 0); end
    return vValue;
end
local tUsage = {
    {"help", "[COMMAND]", "Show available commands or specific usage."},
    {"games list", "", "List linked Studio games."},
    {"sets list", "[--game GAME]", "List card sets."},
    {"sets info", "[--game GAME] [--set SET]", "Show card count and size."},
    {"use game", "GAME", "Select a game by name, UUID or absolute UUID folder and clear the current set.", "Select a game."},
    {"use set", "SET", "Select a card set by name or UUID."},
    {"export", "[--game GAME] [--set SET] --format png|csv [--out PATH] [--row N] [--face front|back|both]", "Export saved cards. Rows start at 1. Face applies to PNG only.", "Export cards as PNG or CSV."},
    {"batch", "FILE", "Run a command file from the OS terminal."},
    {"ls", "[PATH]", "List a folder in the active game."},
    {"cd", "PATH", "Change folders inside the active game."},
    {"pwd", "", "Show the current game folder."},
    {"clear", "", "Clear the terminal."},
    {"history", "", "Show session history."},
    {"exit", "", "Close the session."},
    {"version", "", "Show the CLI version."},
};

local function find(tList, sName)
    check(sName, "Select a game or set by name or UUID.");
    local tFound;
    for _, tItem in ipairs(tList) do
        if (tItem.id:lower() == sName:lower()) then return tItem; end
        if (tItem.name:lower() == sName:lower()) then
            check(not tFound, "Ambiguous name. Use a UUID.");
            tFound = tItem;
        end
    end
    return check(tFound, "Unknown game or set: "..sName);
end

local function game(tSession, sName)
    if (sName:find("[/\\]")) then return Export.gamePath(tSession, sName); end
    return find(Export.list(tSession), sName);
end

function Commands.complete(tSession, sLeft)
    local tMatches = {};
    local sPrefix = sLeft:match("^use game ") or sLeft:match("^use set ");
    if (sPrefix and (sPrefix == "use game " or tSession.game)) then
        local sStart = sLeft:sub(#sPrefix + 1):gsub('^"', ''):lower();
        for _, tItem in ipairs(Export.list(tSession, sPrefix == "use set " and tSession.game)) do
            if (tItem.name:sub(1, #sStart):lower() == sStart) then
                tMatches[#tMatches + 1] = sPrefix..'"'..tItem.name..'"';
            end
        end
    else
        for _, tEntry in ipairs(tUsage) do
            if (tEntry[1]:sub(1, #sLeft) == sLeft) then tMatches[#tMatches + 1] = tEntry[1]; end
        end
    end
    if (#tMatches == 1) then return tMatches[1].." "; end
    if (#tMatches > 1) then print("\n"..table.concat(tMatches, "  ")); end
    return sLeft;
end

-- Keep script output tab-separated. Size terminal columns from the headings and data.
local function printTable(tHeaders, tRows)
    local tWidths, tRules = {}, {};
    for i, sHeader in ipairs(tHeaders) do
        local nWidth = #sHeader;
        for _, tRow in ipairs(tRows) do
            local sValue = tRow[i];
            nWidth = math.max(nWidth, utf8.len(sValue) or #sValue);
        end
        tWidths[i] = nWidth;
        tRules[i] = string.rep("-", nWidth);
    end

    local function printRow(tRow)
        local tCells = {};
        for i, sValue in ipairs(tRow) do
            tCells[i] = sValue;
            if (i < #tHeaders) then
                tCells[i] = sValue..string.rep(" ", tWidths[i] - (utf8.len(sValue) or #sValue));
            end
        end
        print(table.concat(tCells, "  "));
    end

    printRow(tHeaders);
    printRow(tRules);
    for _, tRow in ipairs(tRows) do printRow(tRow); end
end

local function help(sTopic)
    if (sTopic == "") then
        local tRows = {};
        for i, tEntry in ipairs(tUsage) do
            tRows[i] = {tEntry[1], tEntry[4] or tEntry[3]};
        end
        table.sort(tRows, function(a, b) return a[1] < b[1]; end);
        print("Card Forge Studio CLI\n");
        printTable({"Command", "Description"}, tRows);
        print('\nType "help" followed by a command for details.');
        print('Try "help export" or "help sets info".');
        return;
    end

    local bFound = false;
    for _, tEntry in ipairs(tUsage) do
        if (tEntry[1] == sTopic or tEntry[1]:match("^%S+") == sTopic) then
            local sName = tEntry[1] == "batch" and "cfs batch" or tEntry[1];
            if (bFound) then print(); end
            if (sName == "export" or sName == "sets list" or sName == "sets info") then
                local tSwitches = {
                    {"--game", "GAME", "Required unless a game is selected."},
                };
                if (sName ~= "sets list") then
                    tSwitches[#tSwitches + 1] = {"--set", "SET", "Required unless selected for this game."};
                end
                if (sName == "export") then
                    tSwitches[#tSwitches + 1] = {"--format", "png | csv", "Required. Choose the output format."};
                    tSwitches[#tSwitches + 1] = {"--out", "PATH", "Optional. Subfolder or absolute destination."};
                    tSwitches[#tSwitches + 1] = {"--row", "N", "Optional. Starts at 1. Defaults to all rows."};
                    tSwitches[#tSwitches + 1] = {"--face", "front|back|both", "PNG only. Defaults to saved settings."};
                end
                print(sName.."  "..(tEntry[4] or tEntry[3]).."\n");
                printTable({"Switch", "Value", "When to use it"}, tSwitches);
                if (sName == "export") then
                    print("\nDefault folder is the saved destination or the game's Exports folder.");
                end
            else
                print(sName..(tEntry[2] ~= "" and " "..tEntry[2] or "").."\n    "..tEntry[3]);
            end
            bFound = true;
        end
    end
    check(bFound, "Unknown help topic: "..sTopic);
end

function Commands.run(tSession, tArgs)
    local sCmd = tArgs[1];
    if (sCmd == "help" or sCmd == "--help") then return help(table.concat(tArgs, " ", 2)); end
    if (tArgs[#tArgs] == "--help") then return help(table.concat(tArgs, " ", 1, #tArgs - 1)); end
    if (sCmd == "use" and #tArgs == 3) then
        if (tArgs[2] == "game") then
            tSession.game, tSession.set, tSession.folder = game(tSession, tArgs[3]), nil, "";
            return;
        elseif (tArgs[2] == "set") then
            local tSet = find(Export.list(tSession, check(tSession.game, "Select a game first.")), tArgs[3]);
            tSession.set, tSession.folder = tSet, "CardSets/"..tSet.id;
            return;
        end
    end
    if (sCmd == "cd" or sCmd == "ls" or sCmd == "pwd") then
        check(tSession.game, 'No active game. Use "games list", then "use game NAME".');
        check((sCmd == "ls" and #tArgs <= 2) or (sCmd == "cd" and #tArgs == 2) or
            (sCmd == "pwd" and #tArgs == 1), "Invalid arguments. Try help "..sCmd..".");
        local pPath, pFolder = Export.folder(tSession, tArgs[2] or ".");
        if (sCmd == "cd") then tSession.folder = pFolder; return; end
        if (sCmd == "pwd") then return print(pPath); end
        local wx = Export.open(tSession);
        for _, sName in ipairs(Export.names(pPath, wx.wxDIR_FILES + wx.wxDIR_DIRS)) do print(sName); end
        return;
    end
    if (#tArgs == 1) then
        if (sCmd == "version") then return print(Commands.version); end
        if (sCmd == "clear") then return io.write("\27[2J\27[H"); end
        if (sCmd == "exit") then tSession.done = true; return; end
        if (sCmd == "history") then return print(table.concat(tSession.history, "\n")); end
    end
    local bExport = sCmd == "export";
    local bGames = sCmd == "games" and tArgs[2] == "list" and #tArgs == 2;
    local bInfo = sCmd == "sets" and tArgs[2] == "info";
    check(bExport or bGames or bInfo or (sCmd == "sets" and tArgs[2] == "list"), "Invalid command. Try help.");
    local tOptions = {};
    local tAllowed = {game = true, set = bInfo or bExport, format = bExport, face = bExport, out = bExport, row = bExport};
    for i = bExport and 2 or 3, #tArgs, 2 do
        local sKey = tArgs[i]:match("^%-%-(%w+)$");
        check(tAllowed[sKey] and not tOptions[sKey] and tArgs[i + 1] and tArgs[i + 1] ~= "" and
            not tArgs[i + 1]:match("^%-%-"), "Invalid or incomplete option: "..tArgs[i]);
        tOptions[sKey] = tArgs[i + 1];
    end
    if (bExport) then
        tOptions.format = (tOptions.format or ""):upper();
        check(tOptions.format == "PNG" or tOptions.format == "CSV", "Specify --format png|csv.");
        check(not tOptions.face or (tOptions.format == "PNG" and
            ({front = true, back = true, both = true})[tOptions.face]), "Invalid face for this export.");
        if (tOptions.row) then
            tOptions.row = math.tointeger(tOptions.row);
            check(tOptions.row and tOptions.row > 0, "Expected a positive row number.");
        end
    end
    local tGame;
    if (not bGames) then
        tGame = tOptions.game and game(tSession, tOptions.game) or check(tSession.game, "Specify --game.");
    end
    local tList = Export.list(tSession, tGame);
    if (not bInfo and not bExport) then
        if (tSession.showTables) then
            local tEntries = {};
            for i, tItem in ipairs(tList) do tEntries[i] = {tItem.name, tItem.id}; end
            return printTable({bGames and "Game" or "Card Set", "UUID"}, tEntries);
        end
        for _, tItem in ipairs(tList) do print(tItem.name, tItem.id); end
        return;
    end
    local tSet = find(tList, tOptions.set or (tSession.game and tSession.game.id == tGame.id and tSession.set and tSession.set.id));
    if (bExport) then return Export.run(tGame, tSet, tOptions); end
    local tRows = Export.readRows(tGame, tSet);
    local pInfo = tSet.path.."/Info.ini";
    local sWidth = INIFile.GetValue(pInfo, "SETTINGS", "CardWidth");
    local sHeight = INIFile.GetValue(pInfo, "SETTINGS", "CardHeight");
    if (tSession.showTables) then
        return printTable({"Field", "Value"}, {
            {"Game", tGame.name},
            {"Card Set", tSet.name},
            {"UUID", tSet.id},
            {"Cards", tostring(#tRows)},
            {"Pixels", tostring(sWidth).." x "..tostring(sHeight)},
        });
    end
    print("Game", tGame.name);
    print("Set", tSet.name, tSet.id);
    print("Cards", #tRows);
    print("Pixels", sWidth, sHeight);
end

return Commands;