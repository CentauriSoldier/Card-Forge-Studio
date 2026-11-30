-- Official template outlines; coordinates are upload-image pixels at 300 DPI.
return {
    Name         = "Trading Deck",
    DPI          = 300,
    Image        = {Width = 825, Height = 1125},
    FinishedSize = "2.5 x 3.5 in",
    Checked      = "2026-11-29",
    Sources      = {
        "https://www.thegamecrafter.com/make/products/TradingDeck",
        "https://s3.amazonaws.com/www.thegamecrafter.com/templates/trading-card.svg",
    },
    Trim = {
        {"R", 37.5, 37.5, 750, 1050, 0},
    },
    Safe = {
        {"R", 75, 75, 675, 975, 0},
    },
};
