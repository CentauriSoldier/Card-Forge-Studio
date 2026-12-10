-- Official template outlines; coordinates are upload-image pixels at 300 DPI.
return {
    Name         = "Small Square Deck",
    DPI          = 300,
    Image        = {Width = 825, Height = 825},
    FinishedSize = "2.5 x 2.5 in",
    Checked      = "2026-11-29",
    Sources      = {
        "https://www.thegamecrafter.com/make/products/SmallSquareDeck",
        "https://s3.amazonaws.com/www.thegamecrafter.com/templates/small-square-card.svg",
    },
    Trim = {
        {"R", 37.5, 37.5, 750, 750, 37.5},
    },
    Safe = {
        {"R", 75, 75, 675, 675, 37.5},
    },
};
