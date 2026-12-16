# Card Forge Architect

Architect opens from Studio's Game menu for the active game. It provides a visual editor for card games. A print-only project can leave the layout unset.

## Designer controls

- Keep the main menu for global actions such as Save Layout, Delete Object and view controls. Put tools specific to a type of content in its right-hand tab.
- Drag the Profiles, Decks and Phases tabs to rearrange them for this window session. Use Decks to create, edit and assign recipes. Use Phases to define the game's ordered phases.

## Game file

- Keep the game manifest and missing-file setup on the same starter file, `Docs/Templates/Architect.lua`. Update the template with every schema change and verify that a fresh layout opens unchanged.
- The file returns a readable data table. Use double-quoted strings, unsigned integers, and ordered lists of named records. Use 0 and 1 for switches. The parser accepts data only. Avoid comments, expressions and functions.
- Objects start with Player, Game and OutOfGame. Parent and discard source references use one-based object positions within the profile. Parents precede children. Recipe indices refer to the shared Decks list, with zero for an unassigned placement.
- Keep any separate INI preferences human-readable with [Architect] for global settings and dotted subsections for related settings. Avoid packing the design into an encoded string.

## Phases

- Every game starts with exactly one required Setup phase. The Engine must enter Setup once before the first turn even when it contains no actions. Skip Setup on every turn, including turn one. Resuming a game after Setup must never run it again.
- Setup stays first. Its name and timing are fixed. Designers can edit its notes. Other phases follow in creation order and recur each turn. Notes are descriptive only.
- Use SVG action buttons with tooltips and accessible names on Profiles, Decks and Phases. Standard dialog confirmations may keep text. Show the active profile in brackets above the object tree.
- Confirm deletions. Keep at least one profile and block removal of recipes assigned in any profile.

## Player profiles

- A Profile defines the play area for one role. Multiple seats can use the same profile. One profile can serve all players in a symmetric game.
- Use the Profiles tab to create, select or rename a profile. Switching profiles retains unsaved edits. The game shares deck recipes, grid settings and zoom rate. Each profile owns its zone hierarchy, deck placements, discard links and placed dice.
- Set the minimum and maximum players for each profile. A minimum of zero makes a role optional. New profiles allow 0 through 99 players, with a maximum of at least one. The game minimum is the sum of profile minimums, with at least one player. The game maximum is the sum of profile maximums, capped at 99. Required seats cannot exceed 99.
- The Engine will arrange seats using the player count and alliances, keeping allies adjacent and opponents across from each other when possible. Gaps between player zones are unavailable for placement. Whether rolling dice can cross gaps remains open.
- Planned dice pools make temporary dice available when a rule requires them. Show their results before returning them to the pool. Placed dice can remain on the board to track state.

## Player coordinates

- The Player Zone is the root of each profile. New layouts use a 1600 by 1000 build size. The Game Zone occupies (0, 0) through a width of 1500 and height of 1000. The Out of Game Zone starts at (1500, 0) and fills the rightmost 100 units. There are no gutters. Previously saved rectangles take precedence.
- A designer can use a tall, square or wide player area. Shrink or move children first when reducing a parent's size. Children must fit inside the parent.
- Store integer X, Y, width and height in logical units relative to the parent. The Player Zone's top left is the canvas origin. Keep the build size and original coordinates for eventual export. Fit the player area proportionally at runtime and apply its offset once. Preserve proportions on different display shapes.
- The Architect Zone extends CoGZone. CoG owns the parent and child links. Containment, visual stacking and attachments are separate decisions. Overlap alone does not attach objects.

## Editing

- Pin fixes an object's position and size relative to its parent. It stays selectable. Unpin before dragging, resizing, changing its parent or assigning a recipe that changes the footprint. Moving the parent still carries its contents.
- Lock passes canvas clicks through to the next available object, including right-clicks and die pickup. Use the Objects tree to unlock. Children keep their own states. Lock alone leaves tree and Properties editing available.
- Pin and Lock can be combined. The tree shows both states beside the name. Save Layout retains them per placement. Pinned dice may still roll temporarily without changing the saved placement.

- Right-click an object in the tree or canvas for the same commands. Rename edits the Name field. Containers also offer Add Zone and Add Deck. Delete works from Edit, the toolbar, the context menu or the configurable Architect shortcut with tree or canvas focus. Confirm to remove a placement. Move children first. The three starting zones are protected. Removing a placement keeps its recipe and clears its incoming discard links. A warning identifies any destination losing its last restriction.

- The Objects tree and canvas share a selection. Properties edits are exact. The selected outline, edge and corner handles, and upper-right move grip sit above the artwork. Selection leaves the drawing order intact. Use the tree to select a covered object.
- Drag to move, or drag an edge or corner to resize. Nearby sibling and parent edges attract within six screen pixels, even with grid snapping off. Edge alignment takes precedence over grid rounding. Hold Shift during the drag to bypass both. Containment still applies.
- Show Grid and Snap to Grid are independent. The grid starts at the player origin. Defaults are visible, snapping off and 40 units between points. Dense grids omit some dots at low zoom without changing the snapping interval.
- Wheel scrolls vertically, Shift-wheel horizontally and Ctrl-wheel zooms around the pointer. Scrollbars appear on overflow. View offers zoom in, zoom out and fit. The separate Architect Options window adjusts grid spacing and zoom rate. The default zoom step is 25 percent.
- Save Layout writes all profiles and shared recipes to `Architect.lua` at the game root. The editor ignores the earlier packed settings. Close and reopen Architect to read external changes. Saving checks the original file for conflicts and leaves outside edits intact. Switching card sets keeps the same game layout. View zoom and scroll offsets are temporary. Window placement uses Studio's window settings.

## Objects and next decisions

Double-click a tree label to select its Name field. Drag a placement onto a zone to move it with its children. Dropping on the current parent moves it to the end. Moves preserve table coordinates where possible and clamp to fit. An oversized placement must be resized first. The three starting zones stay anchored. Dice and deck placements cannot contain children.

## Access and targeting

- Set defaults on the placement. A recipe describes contents and can be shared by placements with different policies. Pin and Lock affect editing only.
- Scope specifies one instance per player, per alliance or per game. Ownership and current control are separate. Sharing a zone does not transfer ownership of the cards in it. Determine self, ally and opponent relative to the actor at the time of the action.
- Set independent audiences for automatically seeing face-up cards, privately peeking at face-down cards, drawing, placing and selecting. A peek never turns the card over for others. Set both viewing audiences to Nobody to keep a hand blind even to its owner. Revealing the whole hand requires face up and Everyone as the viewing audience. An Inspect grant allows only the specified inspection during resolution. A hidden face may still be selected by position. Never disclose identities or private attributes through the available targets. Explicit seat lists use one-based numbers and inclusive ranges.
- A targeting rule grants its named source one action against matching targets in this placement. Match the card type, card or ability, the target type and the relationship to the target owner or controller. A blank target type accepts any type. Random selection uses the eligible pool. A consent requirement must be satisfied before the action.
- These are positive grants. A targeted action does not authorize browsing, reveal a hidden card or confer lasting control. Game timing, explicit prohibitions, costs and destination restrictions still apply. Check legality again at resolution. Architect stores definitions and previews them. Runtime enforcement belongs to the Engine.

## Fans and Hands

- Fan is a Zone for an ordered spread of cards. Hand specializes Fan with private, persistent defaults. Choose a straight or curved arrangement, facing, spacing, lifetime, capacity and selection limits. Zero capacity means unlimited. The preview uses placeholders, never hidden game data.
- A temporary Fan lasts for its effect. The effect specifies what happens to chosen and remaining cards. Each physical card occupies exactly one zone.

## Decks

- Use Decks to create or edit a named Deck, Booster Pack or Sideboard for the active game. A DeckPlacement extends Zone and can reference one immutable DeckRecipe. New in its properties assigns a new recipe immediately. Edits affect every placement sharing the recipe.
- Save card sets before opening the builder. Add Card uses a set ID and exact card name. Renamed or ambiguous source cards require updating the line. Add Random uses the whole set or an exact column match. Each line draws independently, without replacement unless Allow repeats is checked. Combine lines from multiple sets.
- Double-click a recipe line to change quantity. Use the right Decks tab to inspect or edit recipes and assign one to the selected deck placement. Phases is reserved for later.
- Each placement independently selects Draw or Discard and Face Down or Face Up. New placements default to Draw and Face Down. These settings describe the placement and do not automate game actions.
- Architect previews a temporary build per assigned recipe. CoG peek reads the last card without drawing it. The Studio CLI renders both sides from saved game data into temporary storage. This runs the game's card scripts. Flipping and moving reuse that sample. Editing a recipe or reopening Architect can change random draws. A missing CLI or unsuccessful render leaves a labeled placeholder.
- Architect Options opens as a modal dialog centered over Architect.
- Accept discards from lists other deck placements, Fans and Hands in this profile. Draw disables the checklist without clearing it. Discard activates it. No checks means any source. Otherwise only checked placements may send cards there. References follow the object through renames and moves. The Engine must enforce these restrictions during play.
- Preview Draw creates a temporary CoG BaseDeck with a distinct BaseCard per copy. Apply changes the working recipe. Save Layout persists recipes, names and assignments with the game.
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
