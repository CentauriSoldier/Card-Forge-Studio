--[[!
@fqxn CFS.Windows.Architect.ObjectMenu
@desc Shared edit menu for the player canvas and Objects tree.
!]]
local wx = require("wx");
local ObjectMenu = {};

--[[!
@fqxn CFS.Windows.Architect.ObjectMenu.show
@desc Presents actions for the selected placement. Dispatches after the popup closes.
!]]
function ObjectMenu.show(dOwner, tActions, bContainer, bDelete, oZone, bTree, bAccess)
    local oMenu = wx.wxMenu();
    local fSelected;

    --[[!
    @fqxn CFS.Windows.Architect.ObjectMenu.append
    @desc Registers a command on this temporary popup.
    !]]
    local function append(sLabel, fAction, bEnabled)
        local nID = wx.wxNewId();
        oMenu:Append(nID, sLabel):Enable(bEnabled ~= false);

        --[[!
        @fqxn CFS.Windows.Architect.ObjectMenu.choose
        @desc Records the chosen action for dispatch.
        !]]
        local function fChoose()
            fSelected = fAction;
        end
        oMenu:Connect(nID, wx.wxEVT_COMMAND_MENU_SELECTED, fChoose);
    end

    append("&Edit Code...", tActions.code);
    append("&Rename", tActions.rename);
    append(oZone.isPinned() and "Un&pin" or "&Pin", tActions.pin);
    if (bTree or not oZone.isLocked()) then
        append(oZone.isLocked() and "Un&lock" or "&Lock", tActions.lock);
    end
    if (bAccess) then
        local bSpread = class.isa(oZone, CFS.Architect.Fan);
        append(bSpread and "&Access, Targeting and Spread..." or "&Access and Targeting...", tActions.access);
    end
    if (bContainer) then
        oMenu:AppendSeparator();
        append("Add &Zone", tActions.Zone);
        append("Add D&MZ", tActions.DMZ);
        append("Add &Deck", tActions.Deck);
        append("Add D&iscard", tActions.Discard);
        append("Add &Fan", tActions.Fan);
        append("Add &Hand", tActions.Hand);
    end
    oMenu:AppendSeparator();
    append("Delete &Object...", tActions.remove, bDelete);
    dOwner:PopupMenu(oMenu);
    oMenu:delete();
    if (fSelected) then fSelected(); end
end

return ObjectMenu;
