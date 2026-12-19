--[[!
@fqxn CFS.Architect.API
@desc Host entry point for the gameplay API shared by Architect and Engine.
!]]
local API = {namespace = "CFE"};

--[[!
@fqxn CFS.Architect.API.create
@desc Bind LuaEx gameplay objects to one session. Only the stateless utility
    instance is shared. Class constructors stay outside the script env.
@ret table tMembers Fresh namespace contents for this session.
!]]
function API.create()
    return {
        Game        = CFE.Game(),
        Profile     = CFE.Profile(),
        Player      = CFE.Player(),
        Alliance    = CFE.Alliance(),
        Turn        = CFE.Turn(),
        Phase       = CFE.Phase(),
        Time        = CFE.Time(),
        Event       = CFE.Event(),
        Table       = CFE.Table(),
        Zone        = CFE.Zone(),
        PlayArea    = CFE.PlayArea(),
        DMZ         = CFE.DMZ(),
        Access      = CFE.Access(),
        Selection   = CFE.Selection(),
        CardSet     = CFE.CardSet(),
        Card        = CFE.Card(),
        Deck        = CFE.Deck(),
        Discard     = CFE.Discard(),
        Fan         = CFE.Fan(),
        Hand        = CFE.Hand(),
        Die         = CFE.Die(),
        DicePool    = CFE.DicePool(),
        Roll        = CFE.Roll(),
        Util        = CFE.Util.getInstance(),
    };
end

return API;
