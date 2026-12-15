-- Fixed post-deal snapshot. Keys remain stable if display names change.
local Cards = {
    UUID = "94055df9-c131-2f06-7936-08c44c9c5a64",
    Title = "Run Bun Preview",
    Sets = {
        {Name = "Dog", UUID = "768088e8-882d-d02f-2abb-c93318377da4", Designs = {
            {"vex", "Vex", "Dog"},
        }},
        {Name = "Bun", UUID = "cfb1b889-1691-6ed3-8fec-173c0a11db0a", Designs = {
            {"aisling", "Aisling", "Bun"},
            {"eddie", "Eddie", "Bun"},
            {"katie", "Katie", "Bun"},
            {"florian", "Florian", "Bun"},
        }},
        {Name = "Utility", UUID = "3f86d435-328b-4299-ff05-c70215794fee", Designs = {
            {"day-of-the-bun", "Day of the Bun", "Almanac"},
            {"interval", "Interval", "Interval"},
            {"yes-no", "Yes No", "Choice"},
        }},
        {Name = "Havoc", UUID = "9b89f65f-3e88-2d04-2909-367bde72acc0", Designs = {
            {"waterworks-wreck", "Waterworks Wreck", "Chase"},
            {"wrong-end-of-the-alley", "Wrong End of the Alley", "Startle"},
            {"window-shopping", "Window Shopping", "Prowl"},
            {"the-perfect-carrot", "The Perfect Carrot", "Lure"},
            {"still-warm", "Still Warm", "Scrounge"},
            {"tea-garden-terror", "Tea Garden Terror", "Chase"},
            {"who-rang-that", "Who Rang That!", "Startle"},
            {"tannery-tangle", "Tannery Tangle", "Chase"},
            {"theatre-critic", "Theatre Critic", "Prowl"},
            {"your-table-is-ready", "Your Table Is Ready", "Lure"},
            {"low-tide", "Low Tide", "Scrounge"},
            {"tailor-shop-turmoil", "Tailor Shop Turmoil", "Chase"},
        }},
        {Name = "Survival", UUID = "b6cc44cf-576d-ab63-038a-4a1de206a49e", Designs = {
            {"borrowed-time", "Borrowed Time", "Panic"},
            {"a-change-of-tack", "A Change of Tack", "Guard"},
            {"a-long-reach", "A Long Reach", "Prep"},
            {"a-fine-mesh", "A Fine Mesh", "Scavenge"},
            {"a-bridge-between-friends", "A Bridge Between Friends", "Nice"},
            {"between-the-pages", "Between the Pages", "Panic"},
            {"a-little-push", "A Little Push", "Nasty"},
            {"a-clean-getaway", "A Clean Getaway", "Guard"},
            {"all-wound-up", "All Wound Up", "Prep"},
            {"a-little-attraction", "A Little Attraction", "Scavenge"},
            {"a-coat-of-kindness", "A Coat of Kindness", "Nice"},
            {"a-bad-tern", "A Bad Tern", "Nasty"},
            {"bun-in-a-tin", "Bun in a Tin", "Panic"},
            {"decoy-duty", "Decoy Duty", "Prep"},
            {"a-reel-find", "A Reel Find", "Scavenge"},
        }},
    },
    Opening = {
        {"Dog", "vex"},
        {"Brace A", "aisling", "eddie"},
        {"Brace B", "katie", "florian"},
        {"Day and interval", "day-of-the-bun", "interval"},
        {"Choice A", "yes-no", "yes-no"},
        {"Choice B", "yes-no", "yes-no"},
        {"Dog hand", "waterworks-wreck", "wrong-end-of-the-alley", "window-shopping", "the-perfect-carrot", "still-warm"},
        {"Havoc deck", "tea-garden-terror", "who-rang-that", "tannery-tangle", "theatre-critic", "your-table-is-ready", "low-tide", "tailor-shop-turmoil"},
        {"Bun A hand", "borrowed-time", "a-change-of-tack", "a-long-reach", "a-fine-mesh", "a-bridge-between-friends"},
        {"Bun B hand", "between-the-pages", "a-little-push", "a-clean-getaway", "all-wound-up", "a-little-attraction"},
        {"Survival deck", "a-coat-of-kindness", "a-bad-tern", "bun-in-a-tin", "decoy-duty", "a-reel-find"},
    },
    ByKey = {},
};

-- Exact, versioned manifests. No package text is evaluated.
local tLines = {"Run Bun Preview 1"};
for _, tSet in ipairs(Cards.Sets) do
    table.insert(tLines, tSet.UUID);
    local tRows = {"Run Bun Set 1"};
    for _, tRow in ipairs(tSet.Designs) do
        local sKey = tRow[1];
        local sBack = tSet.Name == "Utility" and sKey or tSet.Name;
        assert(not Cards.ByKey[sKey]);
        Cards.ByKey[sKey] = {Key = sKey, Name = tRow[2], Type = tRow[3], Set = tSet.Name,
            UUID = tSet.UUID, Front = "Front/"..sKey..".png", Back = "Back/"..sBack..".png"};
        table.insert(tRows, table.concat(tRow, "\t").."\t"..sBack);
    end
    tSet.Manifest = table.concat(tRows, "\n");
end
for _, tZone in ipairs(Cards.Opening) do table.insert(tLines, table.concat(tZone, "\t")); end
Cards.Manifest = table.concat(tLines, "\n");
return Cards;
