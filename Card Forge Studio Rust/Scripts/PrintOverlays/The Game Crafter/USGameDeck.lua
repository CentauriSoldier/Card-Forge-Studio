-- Official template outlines; coordinates are upload-image pixels at 300 DPI.
return {
    Name         = "US Game Deck",
    DPI          = 300,
    Image        = {Width = 750, Height = 1125},
    FinishedSize = "56 x 87 mm",
    Checked      = "2026-11-29",
    Sources      = {
        "https://www.thegamecrafter.com/make/products/USGameDeck",
        "https://s3.amazonaws.com/www.thegamecrafter.com/templates/us-game-card.svg",
    },
    Trim = {
        {"R", 44.291666667, 48.720833333, 661.416666667, 1027.558333333, 64.9625},
    },
    Safe = {
        {"R", 81.795833333, 86.220833333, 586.408333333, 952.558333333, 64.9625},
    },
};
