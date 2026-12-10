# Print overlays

Select a **category**, then an **overlay**, in the main window. Categories are immediate folders here; overlays are their `.lua` files. The profile's `Name` supplies the readable entry label. For example, `The Game Crafter/PokerDeck.lua` appears as **The Game Crafter → Poker Deck**. Entries are sorted by display name. Restart Studio after changing the profile catalog.

The Print Overlay button affects preview composition only: card art, print overlay, then existing guides. Red shading is outside the cut, amber is inside the cut but outside the safe area, and the blue outline bounds the safe area. Background artwork should extend across the full image. The clear center is not a guarantee against printing drift.

Native card dimensions must exactly match the profile's upload-image dimensions. A mismatch is displayed and the overlay is suppressed. No rotation, resizing of the card, or DPI inference is performed. Normal preview zoom still scales the overlay with the displayed bitmap. Front and back share the selected profile.

Selection and enabled state are stored per game/cardset in the existing application configuration, under `PrintOverlay:<game UUID>:<cardset UUID>`, using `Profile` and `Enabled`. New sets default to off with no profile selected. Profile identity is the category folder plus filename; renaming either makes an old saved selection unavailable until another is selected. Invalid profiles are reported and omitted. Profiles are loaded as text-only Lua chunks with an empty environment and must return data, without dependencies or function calls.

## Profile fields

- `Name`: readable overlay name.
- `DPI`: source print resolution, in dots per inch.
- `Image = {Width, Height}`: required upload canvas in whole pixels, including bleed.
- `FinishedSize`: supplier's nominal finished-size wording and units, for reference. It does not replace the cut geometry.
- `Checked`: date the official sources were checked.
- `Sources`: official product and template URLs.
- `Trim`: closed cut outline, in upload-image pixel coordinates.
- `Safe`: closed safe-area outline, in the same coordinates.

Outline commands are ordinary Lua arrays: `{"M", x, y}` starts a contour, `{"L", x, y}` adds a line, `{"C", x1, y1, x2, y2, x, y}` adds a cubic curve, and `{"Z"}` closes it. `{"R", x, y, width, height, radius}` is a closed rounded rectangle (radius zero means square corners); `{"E", x, y, width, height}` is a closed ellipse. Coordinates use the upper-left image origin, increasing rightward/downward. Commands are absolute. Curved templates retain their actual cubic paths rather than inventing a uniform corner radius.

**Bleed is the region between the image boundary and Trim.** The unsafe inner margin is the region between Trim and Safe. These are geometric regions, not a single inset that can accurately describe every shape. For rectangle profiles, an inset from the image edge differs from an inset from the cut edge. Authors must supply contained, non-self-intersecting outlines: Safe inside Trim inside Image. The loader checks command structure and finite numbers; the author must verify geometric containment and source accuracy.

## The Game Crafter sources

The 24 profiles cover the card products listed by the [official catalog](https://www.thegamecrafter.com/make/products?menu%5Bcategory%5D=Cards) on 2026-11-29. Each profile records its exact product and SVG template URLs. Foil variants have separate entries even where their template geometry is shared. These guides describe cutting/safety geometry, not foil layers or clear-card ink behavior.

[TGC's template guidance](https://help.thegamecrafter.com/article/39-templates) specifies 300 DPI and approximate cut/safe distances of 37.5/75 pixels from the image edge for the illustrated standard card. Individual templates take precedence here. Their SVG viewBoxes were mapped to the official upload dimensions; small template offsets and rounding are retained. Trading's dashed safe rectangle is reconstructed from its four corner coordinates. No template artwork, instructional text or decorative elements are included.

Other printers and print-and-play formats can use their own category folder and this same Lua data format. Use verified source dimensions and geometry; do not borrow TGC insets for an unrelated format.

## Verification

From Studio's `Bin` directory, run `lua.exe ../Scripts/Tests/PrintOverlays.lua`. Tests use native offscreen drawing and synthetic card callbacks; they do not open Studio or modify game files. They check the shipped profiles, scaling, bleed/safe pixels, guide ordering, mismatch handling, category selection and saved state, unchanged stored card pixels and front/back PNG output. Live main-window layout and interaction still require a separate visual check.
