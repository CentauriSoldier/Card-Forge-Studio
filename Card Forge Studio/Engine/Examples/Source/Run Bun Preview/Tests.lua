-- Run from Engine/Bin/Windows with Studio lua.exe and the absolute Engine path.
local pRoot = assert(arg[1]);
package.path = pRoot.."/?.lua;"..pRoot.."/?/init.lua;"..pRoot.."/../Scripts/Plugins/?.lua;"
    ..pRoot.."/../Scripts/Plugins/?/init.lua;"..pRoot.."/Scripts/Plugins/?.lua;"..pRoot.."/Scripts/Plugins/?/init.lua";
require("LuaEx.init");
require("CoG.load")();
package.path = package.path..";"..pRoot.."/../Scripts/?.lua";
local wx = require("wx");
local pSource = pRoot.."/Examples/Source/Run Bun Preview/";
local Cards = dofile(pSource.."Cards.lua");
local create = dofile(pSource.."Game.lua");
local function test()
    local g = create(Cards);
    local function act(sSeat, sAction, nIndex, sZone, sTarget)
        local v = g.view(sSeat);
        local tCard = nIndex and v.Zones[sZone or sSeat.." hand"][nIndex];
        assert(g.request(sSeat, v.Revision, sAction, tCard and tCard.ID, sTarget, 1));
    end
    local a, b, d = "Bun A", "Bun B", "Dog";
    assert(g.check() == 38 and not g.request(a, 0, "Draw"));
    assert(not g.view(d).Zones["Bun A hand"][1].ID);
    act(a, "Discard", 2);
    act(b, "Discard", 2);
    act(a, "Draw");
    act(b, "Draw");
    assert(g.view(a).Zones["Bun A hand"][5].Name == "A Coat of Kindness");
    assert(g.view(b).Zones["Bun B hand"][5].Name == "A Bad Tern");
    for i = 1, 2 do act(a, "Discard", 1); act(a, "Draw"); end
    act(a, "Discard", 1);
    act(b, "Discard", 1);
    local nLast = g.view(b).Revision;
    act(a, "Draw");
    assert(not g.request(b, nLast, "Draw") and #g.view(a).Zones["Survival deck"] == 0);
    act(d, "Discard", 5);
    act(d, "Draw");
    assert(g.view(d).Zones["Dog hand"][5].Name == "Tea Garden Terror");
    act(a, "Play", 1, "Choice A");
    assert(#g.view(a).Zones["Choice A"] == 1 and #g.view(b).Zones["Choice B"] == 2);
    for _, sMode in ipairs({"Panic", "Pass", "Skip"}) do
        g = create(Cards);
        act(d, "Play", 1, nil, "Brace A");
        assert(g.view(a).Zones["Brace A"][1].Inspect == "Front/aisling.png");
        assert(not g.view(b).Zones["Brace A"][1].Inspect and not g.view(d).Zones["Brace A"][1].ID);
        if (sMode == "Skip") then act(d, "Pass"); else
            act(d, "Play", 1);
            assert(g.view(a).Phase == "Panic");
            assert(not g.request(b, 2, "Play", g.view(b).Zones["Bun B hand"][1].ID));
            act(a, sMode == "Pass" and "Pass" or "Play", 1);
            assert(not g.request(a, 2, "Pass"));
        end
        assert(g.view(b).Phase == "Other");
        act(b, "Play", 2);
        act(b, "Pass");
        assert(g.view(a).Phase == "Prep");
        act(a, "Play", sMode == "Panic" and 2 or 3);
        assert(g.view(a).Phase == "Table" and g.check() == 38);
    end
    print("PASS: opening, both decks, race, hidden views, Choice, responses and passes.");
    local Preview = require("Scripts.Services.RunBunPreview");
    local tImages, dispose = Preview.load(pRoot);
    local nCount = 0;
    for _, oImage in pairs(tImages) do assert(oImage:IsOk()); nCount = nCount + 1; end
    assert(nCount == 42);
    dispose();
    print("PASS: archive identity, manifests, 35 fronts, 7 backs.");
    local wxLuma = require("wxLuma")();
    local Window = require("Scripts.Windows.Main").create(pRoot, wxLuma);
    local List = Window.Welcome.Games;
    local nPreview = #List.Items;
    assert(List.getItem(nPreview).Title == "Run Bun Preview");
    List.setValue(nPreview, true);
    assert(List.getSelected()[1] == nPreview);
    local Page = Preview.create(Window.Frame, pRoot);
    local oBitmap = wx.wxBitmap(1200, 760);
    local dc = wx.wxMemoryDC();
    dc:SelectObject(oBitmap);
    Page.paint(dc, 940, 640);
    Page.paint(dc, 1200, 760);
    local tPhases = {"Table", "Startle", "Startle", "Panic", "Covered", "Panic", "Table", "Table"};
    for i, tPoint in ipairs({{302, 560}, {145, 125}, {420, 565}, {930, 735},
        {295, 22}, {600, 391}, {1008, 27}, {1008, 27}}) do
        Page.click(tPoint[1], tPoint[2]);
        assert(Page.status() == tPhases[i], "Click "..i.." produced "..Page.status());
        Page.paint(dc, 1200, 760);
    end
    dc:SelectObject(wx.wxNullBitmap);
    dc:delete();
    oBitmap:delete();
    Page.dispose();
    Page.Frame:Destroy();
    Window.Frame:Close();
    print("PASS: library, native drawing, clicks, seat switch, double restart and disposal.");
end
local bOK, sError = xpcall(test, debug.traceback);
if (not bOK) then print(sError); end
os.exit(bOK and 0 or 1);
