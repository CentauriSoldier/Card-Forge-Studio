-- Official template outlines; coordinates are upload-image pixels at 300 DPI.
return {
    Name         = "Micro Deck",
    DPI          = 300,
    Image        = {Width = 450, Height = 600},
    FinishedSize = "1.25 x 1.75 in",
    Checked      = "2026-11-29",
    Sources      = {
        "https://www.thegamecrafter.com/make/products/MicroDeck",
        "https://s3.amazonaws.com/www.thegamecrafter.com/templates/micro-card.svg",
    },
    Trim = {
        {"R", 37.5, 37.5, 375, 525, 37.5},
    },
    Safe = {
        {"R", 75, 75, 300, 450, 37.5},
    },
};
