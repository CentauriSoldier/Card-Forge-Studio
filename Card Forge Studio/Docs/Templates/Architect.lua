return {
    Version = 1,
    Clock = {},
    Grid = {
        { Visible = 1, Snap = 0, Spacing = 40, ZoomRate = 25 },
    },
    Table = {
        { Kind = "Table", Name = "Table Zone", X = 0, Y = 0, Width = 1600, Height = 1000 },
    },
    Decks = {},
    Phases = {
        { Name = "Setup", Timing = "BeforeFirstTurn", Notes = "" },
    },
    Profiles = {
        {
            Name = "Player 1",
            Minimum = 0,
            Maximum = 99,
            Objects = {
                { Kind = "Player", Name = "Player Zone", X = 0, Y = 0, Width = 1600, Height = 1000 },
                { Kind = "Game", Name = "Game Zone", Parent = 1, X = 0, Y = 0, Width = 1500, Height = 1000 },
                { Kind = "OutOfGame", Name = "Out of Game Zone", Parent = 1, X = 1500, Y = 0, Width = 100, Height = 1000 },
            },
        },
    },
}
