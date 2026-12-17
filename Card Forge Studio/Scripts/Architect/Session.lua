--[[!
@fqxn CFS.Architect.Session
@desc Creates the saved game snapshot and gameplay env for one Architect window.
!]]
local Decks = require("Architect.Decks");
local GameEnv = require("Architect.GameEnv");
local Session = {};

--[[!
@fqxn CFS.Architect.Session.open
@desc Load saved rows without activating any set or evaluating user scripts.
    Publish the complete catalog only after every set succeeds.
@param function fProgress Reports completed and total sets and the next set name.
@ret table tSession Window-owned data, excluded from layout serialization.
!]]
function Session.open(fProgress)
    local oGame = assert(ProcSys.GetActiveGame(), "Open a game first.");
    local tGame = {id=oGame.GetUUID(), name=oGame.GetName()};
    local tEnv, fUpdate = GameEnv.create();
    local tCatalog = Decks.catalog(fProgress);
    assert(ProcSys.GetActiveGame() == oGame, "Active game changed while loading Architect.");
    fUpdate({Game=tGame, CardSets=tCatalog});
    return {game=tGame, catalog=tCatalog, env=tEnv, update=fUpdate};
end

return Session;
