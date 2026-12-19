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
@param any oSession Optional local development session.
@ret table Window Frame and Welcome page references.
!]]
function Main.create(pRoot, wxLuma, oSession)
    local oFrame = wx.wxFrame(wx.NULL, wx.wxID_ANY, "Card Forge Engine",
        wx.wxDefaultPosition, wx.wxSize(1400, 720), wx.wxDEFAULT_FRAME_STYLE);
    oFrame:SetMinClientSize(wx.wxSize(920, 620));
    local oIcon = wx.wxIcon(pRoot.."/Bin/Windows/Card Forge Engine.ico", wx.wxBITMAP_TYPE_ICO);
    assert(oIcon:IsOk(), "Cannot load the Card Forge Engine icon.");
    oFrame:SetIcon(oIcon);

    if (oSession) then
        oFrame:SetTitle(oSession.getTitle().." - Card Forge Engine (Development)");
        local Page = require("Scripts.Pages.Game").create(oFrame,oSession,pRoot);
        local oSizer = wx.wxBoxSizer(wx.wxVERTICAL);
        oSizer:Add(Page.Control,1,wx.wxEXPAND);
        oFrame:SetSizer(oSizer);
        oFrame:Centre();
        local function fullscreen(bEnable)
            oFrame:ShowFullScreen(bEnable);
            oFrame:Layout();
            Page.Control:Layout();
            Page.Canvas:SetFocus();
            Page.Canvas:Refresh(false);
        end
        local function onKey(e)
            local key = e:GetKeyCode();
            if (Page.Log.key(key)) then return; end
            if (key==wx.WXK_ESCAPE) then
                oFrame:Close();
            elseif (key==wx.WXK_F11) then
                local ok,reason=pcall(fullscreen,not oFrame:IsFullScreen());
                if (not ok) then Page.failure("Fullscreen change failed.",reason); end
            else
                e:Skip();
            end
        end
        oFrame:Connect(wx.wxEVT_CHAR_HOOK,onKey);
        -- Some native canvas messages arrive directly without a frame hook.
        Page.Canvas:Connect(wx.wxEVT_KEY_DOWN,onKey);
        fullscreen(true);
        oFrame:Connect(wx.wxEVT_CLOSE_WINDOW,function(e)
            if (Page.dispose(function() oFrame:Close(); end) or not e:CanVeto()) then
                e:Skip();
            else
                e:Veto();
                oFrame:Hide();
            end
        end);
        return {Frame=oFrame,Game=Page};
    end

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