# Game or card set?

Use the game for resources that several sets should share, and the card set for work that belongs to that set. A common text style or helper module can serve multiple sets; a set's dimensions, card rows, and front/back layout are set-specific.

The resource root normally points to the game's files. A standalone imported card set can bring bundled dependencies with it, and Card Forge Studio resolves its resource root accordingly. This is why code should use the supplied path and import systems instead of a hard-coded drive path.

Before editing a file reached through Browse, check which game or set is active. A shared helper change can affect more than the card currently displayed. Try changes in the practice game first and keep a saved copy before changing a working project's shared resources.
