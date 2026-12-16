# Card Forge Architect

Architect opens from Studio's Game menu for the active game. It provides a visual editor for card games. A print-only project can leave the layout unset.

## Table and coordinates

- The Table Zone is the root. New layouts use a 1600 by 1000 build size. The Game Zone occupies (0, 0) through a width of 1500 and height of 1000. The Out of Game Zone starts at (1500, 0) and fills the rightmost 100 units. There are no gutters. Previously saved rectangles take precedence.
- A designer can use a tall, square or wide table. Shrink or move children first when reducing a parent's size. Children must fit inside the parent.
- Store integer X, Y, width and height in logical units relative to the parent. The table's top left is the canvas origin. Keep the build size and original coordinates for eventual export. Fit the table proportionally at runtime and apply its offset once. Preserve proportions on different display shapes.
- The Architect Zone extends CoGZone. CoG owns the parent and child links. Containment, visual stacking and attachments are separate decisions. Overlap alone does not attach objects.

## Editing

- The Objects tree and canvas share a selection. Properties edits are exact. The selected outline, edge and corner handles, and upper-right move grip sit above the artwork. Selection leaves the drawing order intact. Use the tree to select a covered object.
- Drag to move, or drag an edge or corner to resize. Nearby sibling and parent edges attract within six screen pixels, even with grid snapping off. Edge alignment takes precedence over grid rounding. Hold Shift during the drag to bypass both. Containment still applies.
- Show Grid and Snap to Grid are independent. The grid starts at the table origin. Defaults are visible, snapping off and 40 units between points. Dense grids omit some dots at low zoom without changing the snapping interval.
- Wheel scrolls vertically, Shift-wheel horizontally and Ctrl-wheel zooms around the pointer. Scrollbars appear on overflow. View offers zoom in, zoom out and fit. The separate Architect Options window adjusts grid spacing and zoom rate. The default zoom step is 25 percent.
- Save Layout writes the hierarchy, rectangles, grid preferences and zoom rate to the game's Info.ini under Architect. Switching card sets keeps the same game layout. View zoom and scroll offsets are temporary. Window placement uses Studio's window settings.

## Objects and next decisions

Double-click a tree label to select its Name field. Drag a placement onto a zone to move it with its children. Dropping on the current parent moves it to the end. Moves preserve table coordinates where possible and clamp to fit. An oversized placement must be resized first. The three starting zones stay anchored. Dice and deck placements cannot contain children.

## Decks

- Use Decks to create or edit a named Deck, Booster Pack or Sideboard for the active game. A Deck placement can reference any one recipe. New in its properties assigns a new recipe immediately. Edits affect every placement sharing the recipe.
- Save card sets before opening the builder. Add Card uses a set ID and exact card name. Renamed or ambiguous source cards require updating the line. Add Random uses the whole set or an exact column match. Each line draws independently, without replacement unless Allow repeats is checked. Combine lines from multiple sets.
- Double-click a recipe line to change quantity. Use the right Decks tab to inspect or edit recipes and assign one to the selected deck placement. Phases is reserved for later.
- Each placement independently selects Draw or Discard and Face Down or Face Up. Older layouts default to Draw and Face Down. These settings describe the placement and do not automate game actions.
- Architect previews a temporary build per assigned recipe. CoG peek reads the last card without drawing it. The Studio CLI renders both sides from saved game data into temporary storage. This runs the game's card scripts. Flipping and moving reuse that sample. Editing a recipe or reopening Architect can change random draws. A missing CLI or unsuccessful render leaves a labeled placeholder.
- Architect Options opens as a modal dialog centered over Architect.
- Accept discards from lists other deck placements, including unassigned decks. Draw disables the checklist without clearing it. Discard activates it. No checks means any source. Otherwise only checked placements may send cards there. References follow the object through renames and moves. Hand placements and Engine enforcement remain future work.
- Preview Draw creates a temporary CoG BaseDeck with a distinct BaseCard per copy. Apply changes the working recipe. Save Layout persists recipes, names and assignments with the game. Older Studio builds cannot read layouts with the added recipe or name data.
- Decks remain stationary during View > Roll Dice. Dice do not collide with decks.

## Physical scale

- Use 64 table units per inch and treat saved card set dimensions as 300 DPI. An unassigned deck starts at 160 by 224 units. For an assigned recipe, the source card with the largest pixel area determines the footprint. Ties use the first such set. Scale each preview proportionally to fit and center it. A draw cannot resize the placement.
- Portrait and landscape sets cannot be combined in a recipe. Square cards work with either. The Deck Builder checks each added line and checks again before preview and apply.
- The recipe's Print Profile selects only a cut outline. Default shows the full source rectangle. Named profiles map their Trim path to the face, retaining the artwork inside the cut including the margin beyond Safe. No guide lines appear. Front and back use the same shape. A missing profile keeps its stored ID and displays a placeholder.
- Dice and decks have fixed footprints. Zoom changes only their display. Dice use representative outer diameters in millimeters, with the D6 calibrated to a 16 mm edge. Layout compensates for the renderer's clearance. Saved sizes are normalized on load where they fit. Architect retains oversized legacy placements with a warning. Only Save Layout commits changes.

## Future objects

- Plan explicit layer ordering separately from selection and the containment tree.
- A Deck Group can associate draw and discard decks. Keep one physical location per card.
- The toolbar reserves places for individual cards, a coin, tokens and a numeric counter.
