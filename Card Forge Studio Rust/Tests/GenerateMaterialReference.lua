-- Isolated reference test: run with Studio's existing wxLua executable.
-- Only the caller-supplied output prefix is written. Application source is read-only.
local wx = require("wx");
rawtype = type;
local pSource, pOutput = assert(arg[1]), assert(arg[2]);
local hSource = assert(io.open(pSource, "rb"));
local sSource = hSource:read("a"); hSource:close();
local function capture(nWidth, nHeight, nFontHeight, tAlpha, tRGB, tOpacity)
    local tMask, tRGBA = {}, {};
    for nIndex = 1, #tAlpha do
        tMask[nIndex] = string.char(tAlpha[nIndex]);
        tRGBA[nIndex] = tRGB[nIndex]..tOpacity[nIndex];
    end
    local hMask = assert(io.open(pOutput..".mask", "wb")); hMask:write(table.concat(tMask)); hMask:close();
    local hReference = assert(io.open(pOutput..".rgba", "wb")); hReference:write(table.concat(tRGBA)); hReference:close();
    print("MASK", nWidth, nHeight, nFontHeight); io.stdout:flush();
end
local nCount;
sSource, nCount = sSource:gsub("    local oResult = wx.wxImage%(nW, nH%);", "    capture(nW, nH, nHeight, tAlpha, tRGB, tOpacity);\n    local oResult = wx.wxImage(nW, nH);", 1);
assert(nCount == 1);
local tEnvironment = setmetatable({capture = capture}, {__index = _G});
local TextEffects = assert(load(sSource, "@material-reference", "t", tEnvironment))();
local oFont = wx.wxFont(32, wx.wxFONTFAMILY_SWISS, wx.wxFONTSTYLE_NORMAL, wx.wxFONTWEIGHT_BOLD);
local sEffect = arg[3] or "StampedSilver";
local tEffect = TextEffects.Get(sEffect, nil, "missing", {});
TextEffects.Render(oFont, 0, "LONG RANGE AIR DEFENSE", sEffect, tEffect);
TextEffects.Clear(); oFont:delete(); os.exit(0);
