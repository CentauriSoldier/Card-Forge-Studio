# Print overlays

Open **Options > Card Set > Print Profile** and choose a category and profile. Categories are immediate folders here; overlays are their `.lua` files. The profile's `Name` supplies the readable entry label. For example, `The Game Crafter/PokerDeck.lua` appears as **The Game Crafter → Poker Deck**. Entries are sorted by display name. Restart Studio after changing the profile catalog.

Show Print Overlay affects only the preview. Studio draws the card art first, then the print overlay, then the guides. Red shading is outside the cut, amber is inside the cut but outside the safe area, and the blue outline bounds the safe area. Background artwork should extend across the full image. The clear center is not a guarantee against printing drift.

Native card dimensions must exactly match the profile's upload-image dimensions. A mismatch is displayed and the overlay is suppressed. No rotation, resizing of the card, or DPI inference is performed. Normal preview zoom still scales the overlay with the displayed bitmap. Front and back share the selected profile.

Studio stores the selected profile, visibility and opacity in the card set's `Info.ini` under `[SETTINGS]` as `PrintOverlayProfile`, `PrintOverlayEnabled` and `PrintOverlayOpacity`. Older sets use their previous local preferences until you apply Options or toggle the overlay. The Key Map shortcut is global and toggles visibility only for the active set. New sets default to off with no profile selected and 100% opacity. Profile identity is the category folder plus filename; renaming either makes an old saved selection unavailable until another is selected. Invalid profiles are reported and omitted. Profiles are loaded as text-only Lua chunks with an empty environment and must return data, without dependencies or function calls.

## Sample preview

Select a profile to see a sample at the profile's aspect ratio. The sample keeps the overlay visible even when the Forge overlay is disabled. While measuring, the overlay dims and dashed lines extend from both ruler endpoints across the sample. The shaded spans show the selected horizontal and vertical distances. Click a measurement row to move both rulers. Columns show pixels, inches and millimeters using the profile DPI. Bleed runs from the upload edge to the cut, and margin runs from the cut to the safe area. L / T means left and top. R / B means right and bottom. The measurements compare the outer bounds of the outlines. Distances around corners and curves vary.

**Forge measurement units** lets each card set display any combination of pixels, inches and millimeters. All three start enabled. Clearing all three hides Forge rulers while keeping the colored overlay. The Settings preview always uses all three units when measurements are visible.

Place each preview PNG in `Images/Print Profile Samples/<category>/` using the profile filename with the extension changed to `.png`. Profiles without artwork use a plain background. Sample artwork appears only in Settings. Apply or OK saves the profile, visibility, opacity and units for this set and updates Forge. Cancel discards changes since the last Apply. Clearing all units hides the rulers and measurement rows in the sample while keeping card sizes visible. Neither rulers nor overlay appear in exports.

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
