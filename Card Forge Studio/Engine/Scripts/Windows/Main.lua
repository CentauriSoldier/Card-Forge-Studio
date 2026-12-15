--[[!
@fqxn CardForgeEngine.Windows.Main
@desc Owns the single native application window and its welcome page.
!]]
local wx = require("wx");
local Welcome = require("Scripts.Pages.Welcome");
local GameDiscovery = require("Scripts.Services.GameDiscovery");
local Main = {};

--[[!
@fqxn CardForgeEngine.Windows.Main.create
@desc Creates the application shell, icon, page layout and page-resource cleanup.
@param string pRoot Installation root.
@param table wxLuma The loaded local widget framework.
@ret table Window Frame and Welcome page references.
!]]
function Main.create(pRoot, wxLuma)
    local oFrame = wx.wxFrame(wx.NULL, wx.wxID_ANY, "Card Forge Engine",
        wx.wxDefaultPosition, wx.wxSize(1400, 720), wx.wxDEFAULT_FRAME_STYLE);
    oFrame:SetMinClientSize(wx.wxSize(920, 620));
    local oIcon = wx.wxIcon(pRoot.."/Bin/Windows/Card Forge Engine.ico", wx.wxBITMAP_TYPE_ICO);
    assert(oIcon:IsOk(), "Cannot load the Card Forge Engine icon.");
    oFrame:SetIcon(oIcon);

    local oTestWindow;
    local oMenuBar = wx.wxMenuBar();
    local oTools = wx.wxMenu();
    local oTestSuite = oTools:Append(wx.wxID_ANY, "Test Suite");
    oMenuBar:Append(oTools, "&Tools");
    oFrame:SetMenuBar(oMenuBar);
    oFrame:Connect(oTestSuite:GetId(), wx.wxEVT_COMMAND_MENU_SELECTED, function()
        if (oTestWindow) then
            oTestWindow:Raise();
            return;
        end

        -- The window borrows the application's theme and can be reopened after closing.
        oTestWindow = require("Scripts.Windows.TestSuite").create(oFrame, wxLuma, pRoot);
        oTestWindow:Connect(wx.wxEVT_CLOSE_WINDOW, function(jEvent)
            oTestWindow = nil;
            jEvent:Skip();
        end);
        oTestWindow:Show(true);
    end);

    local Page = Welcome.create(oFrame, pRoot, wxLuma);
    -- Inventory packages without loading game code. Keep diagnostics available
    -- on the window so a later library UI can display individual scan failures.
    local tGames, tDiscoveryIssues = GameDiscovery.scan();
    local Preview = require("Scripts.Services.RunBunPreview");
    local bFound, tPreview = pcall(Preview.find, pRoot);
    if (bFound) then table.insert(tGames, tPreview); end
    Page.Games.setItems(tGames);
    local oSizer = wx.wxBoxSizer(wx.wxVERTICAL);
    oSizer:Add(Page.Control, 1, wx.wxEXPAND);
    local oBar = wx.wxBoxSizer(wx.wxHORIZONTAL);
    local oNote = wx.wxStaticText(oFrame, wx.wxID_ANY, bFound and "Select Run Bun Preview to play locally." or tostring(tPreview));
    local oOpen = wx.wxButton(oFrame, wx.wxID_ANY, "Open table");
    oOpen:Enable(false);
    oBar:Add(oNote, 1, wx.wxALIGN_CENTER_VERTICAL + wx.wxLEFT, 16);
    oBar:Add(oOpen, 0, wx.wxALL, 8);
    oSizer:Add(oBar, 0, wx.wxEXPAND);
    local tTable;
    local function selected()
        return bFound and tGames[Page.Games.getSelected()[1]] == tPreview;
    end
    local function openTable()
        if (not selected()) then return; end
        if (tTable) then tTable.Frame:Raise(); return; end
        oOpen:Enable(false);
        local bOK, vPage = pcall(Preview.create, oFrame, pRoot);
        oOpen:Enable(true);
        if (not bOK) then
            oNote:SetLabel(tostring(vPage));
            oFrame:Layout();
            return;
        end
        tTable = vPage;
        tTable.Frame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
            tTable.dispose();
            tTable = nil;
            oEvent:Skip();
        end);
        tTable.Frame:Show(true);
    end
    Page.Games.on("selectionChanged", function()
        oOpen:Enable(selected());
        oNote:SetLabel(selected() and "Run Bun Preview    /    Bun, Dog, Havoc, Survival, Utility    /    38 cards"
            or "Select Run Bun Preview to play locally.");
        oFrame:Layout();
    end);
    Page.Games.on("itemActivated", openTable);
    oOpen:Connect(wx.wxEVT_COMMAND_BUTTON_CLICKED, openTable);
    oFrame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
        if (tTable) then tTable.Frame:Close(); end
        oEvent:Skip();
    end);
    oFrame:SetSizer(oSizer);
    oFrame:Centre();

    -- Dispose drawing resources while child controls are still valid.
    oFrame:Connect(wx.wxEVT_CLOSE_WINDOW, function(oEvent)
        if (oTestWindow) then oTestWindow:Close(); end
        Page.dispose();
        oEvent:Skip();
    end);
    return {Frame = oFrame, Welcome = Page, DiscoveryIssues = tDiscoveryIssues};
end

return Main;