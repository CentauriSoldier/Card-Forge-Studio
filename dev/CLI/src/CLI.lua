-- Shared command loop. Shell syntax is deliberately limited to words and quotes.
local pRoot, sOS, tArgs = ...;
local tSession = {root = pRoot, platform = sOS, history = {}, folder = "", showTables = interactive and tArgs[1] ~= "batch"};
local Commands = require("CFSCLI.Commands");
local function words(sLine)
    local tParts, sPart, sQuote = {}, nil, nil;
    for sChar in sLine:gmatch(".") do
        if (sQuote) then
            if (sChar == sQuote) then sQuote = nil; else sPart = sPart..sChar; end
        elseif (sChar == '"' or sChar == "'") then
            sQuote, sPart = sChar, sPart or "";
        elseif (sChar:match("%s")) then
            if (sPart) then tParts[#tParts + 1], sPart = sPart, nil; end
        else
            sPart = (sPart or "")..sChar;
        end
    end
    if (sQuote) then error("Unclosed quote", 0); end
    if (sPart) then tParts[#tParts + 1] = sPart; end
    return tParts;
end

local function readLine()
    local tHistory = tSession.history;
    local nHistory, sDraft = #tHistory + 1, "";
    local sLeft, sRight = "", "";
    local sPrompt = "cfs"..(tSession.game and ("["..tSession.game.name..
        (tSession.set and (" / "..tSession.set.name) or "").."]") or "").."> ";
    while true do
        io.write("\r\27[2K", sPrompt, sLeft, sRight);
        if (#sRight > 0) then io.write("\27[", tostring(utf8.len(sRight)), "D"); end
        io.flush();
        local nKey = readKey();
        if (nKey == 10 or nKey == 13) then
            print();
            local sLine = sLeft..sRight;
            if (sLine:find("%S") and tHistory[#tHistory] ~= sLine) then tHistory[#tHistory + 1] = sLine; end
            return sLine;
        elseif (nKey == 4) then print(); return;
        elseif (nKey == 3) then print(); return "";
        elseif (nKey == -1 or nKey == -2) then
            if (nHistory > #tHistory) then sDraft = sLeft..sRight; end
            nHistory = math.max(1, math.min(#tHistory + 1, nHistory + (nKey == -1 and -1 or 1)));
            sLeft, sRight = tHistory[nHistory] or sDraft, "";
        elseif (nKey == -6) then sLeft, sRight = "", sLeft..sRight;
        elseif (nKey == -7) then sLeft, sRight = sLeft..sRight, "";
        elseif ((nKey == 8 or nKey == 127 or nKey == -3) and #sLeft > 0) then
            local nAt = utf8.offset(sLeft, -1);
            if (nKey == -3) then sRight = sLeft:sub(nAt)..sRight; end
            sLeft = sLeft:sub(1, nAt - 1);
        elseif ((nKey == -4 or nKey == -5) and #sRight > 0) then
            local nAt = utf8.offset(sRight, 2);
            if (nKey == -4) then sLeft = sLeft..sRight:sub(1, nAt - 1); end
            sRight = sRight:sub(nAt);
        elseif (nKey == 9) then
            local bOK, sNew = pcall(Commands.complete, tSession, sLeft);
            if (bOK) then sLeft = sNew; else print("\n"..tostring(sNew)); end
        elseif (nKey >= 32 and nKey ~= 127 and nKey <= 0x10FFFF and (nKey < 0xD800 or nKey > 0xDFFF)) then
            sLeft = sLeft..utf8.char(nKey);
        end
    end
end

local function execute(tInput)
    if (#tInput == 0) then return; end
    Commands.run(tSession, tInput);
end

local function main()
    if (#tArgs > 0 and tArgs[1] ~= "batch") then return execute(tArgs); end
    local hInput;
    if (#tArgs > 0) then
        if (#tArgs ~= 2) then error("Usage: cfs batch FILE", 0); end
        local sReason;
        hInput, sReason = io.open(tArgs[2], "rb");
        if (not hInput) then error(sReason, 0); end
    end
    local bPrompt = interactive and not hInput;
    if (bPrompt) then
        print();
        print("Card Forge Studio CLI "..Commands.version);
        print();
    end
    local nLine = 0;
    while not tSession.done do
        local sLine;
        if (bPrompt) then sLine = readLine(); else sLine = (hInput or io.stdin):read("l"); end
        if (not sLine) then break; end
        nLine = nLine + 1;
        sLine = sLine:gsub("^\239\187\191", "");
        if (not sLine:match("^%s*#")) then
            local bOK, sError = pcall(function() execute(words(sLine)); end);
            if (not bOK) then
                if (not bPrompt) then
                    if (hInput) then hInput:close(); end
                    error("line "..nLine..": "..tostring(sError), 0);
                end
                io.stderr:write("cfs: ", tostring(sError), "\n");
            end
        end
    end
    if (hInput) then hInput:close(); end
end

local bOK, sError = pcall(main);
if (not bOK) then io.stderr:write("cfs: ", tostring(sError), "\n"); end
if (tSession.cleanup) then
    local bClean, sFailure = pcall(tSession.cleanup);
    if (not bClean) then io.stderr:write("Cleanup failed: ", tostring(sFailure), "\n"); bOK = false; end
end
-- Follow Studio startup shutdown after wx is loaded to avoid entering its event loop.
if (package.loaded.wx) then os.exit(bOK and 0 or 1); end
return bOK and 0 or 1;
