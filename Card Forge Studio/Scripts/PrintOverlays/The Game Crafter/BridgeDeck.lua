-- Official template outlines; coordinates are upload-image pixels at 300 DPI.
return {
    Name         = "Bridge Deck",
    DPI          = 300,
    Image        = {Width = 750, Height = 1125},
    FinishedSize = "2.25 x 3.5 in",
    Checked      = "2026-11-29",
    Sources      = {
        "https://www.thegamecrafter.com/make/products/BridgeDeck",
        "https://s3.amazonaws.com/www.thegamecrafter.com/templates/bridge-card.svg",
    },
    Trim = {
        {"R", 37.504166667, 37.1625, 675.05, 1050, 37.5},
    },
    Safe = {
        {"M", 75, 90.9375},
        {"C", 75, 81.954166667, 81.354166667, 74.6875, 89.2, 74.6875},
        {"L", 660.804166667, 74.6875},
        {"C", 668.65, 74.6875, 675.004166667, 81.954166667, 675.004166667, 90.9375},
        {"L", 675.004166667, 1033.383333333},
        {"C", 675.004166667, 1042.358333333, 668.65, 1049.633333333, 660.804166667, 1049.633333333},
        {"L", 89.2, 1049.633333333},
        {"C", 81.358333333, 1049.633333333, 75, 1042.358333333, 75, 1033.383333333},
        {"L", 75, 90.9375},
        {"Z"},
    },
};
