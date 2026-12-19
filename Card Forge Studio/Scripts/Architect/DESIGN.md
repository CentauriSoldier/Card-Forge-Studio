# Card Forge Architect

Architect opens from Studio's Game menu for the active game. It provides a visual editor for card games. A print-only project can leave the layout unset.

## Maintaining Architect Help

For every change, check **Help > Architect Guide**, the affected tooltips, and these notes. Update affected explanations, examples, shortcuts, defaults and limitations in the same change. If the behavior stays the same, record that the review found no help changes necessary in the verification report. Keep the offline guide in `Scripts/Architect/Help/index.html`. Check topic links and search, and keep proposed Engine behavior distinct from features a designer can use today.

Keep **Help > API** available in every build. It opens the bundled `Scripts/Architect/Help/API.html` in the default browser. After changing public CFE comments, use **Help > Rebuild API Docs** and include the refreshed page in the release. Restart Studio first if registered classes or methods changed. Only development builds show the separator and rebuild command. The builder reads registered classes through the editor documentation scanner and leaves game files and Studio docs alone.

## Framework reuse

Check CoG, LuaEx and wxLuma before implementing a feature. Prefer an existing framework component when it provides the required behavior. For example, use wxLuma Tree for drag feedback and sibling positions and CoG for zone ownership. Ordinary controls such as native spinners are fine.

## Coding conventions

In LuaEx classes, place the opening brace on the same line as its declaration. This applies to namespaces, classes, constructors, methods and any other brace-delimited declaration.

The planned Engine factory API must let game scripts create every Architect object type at startup or during play. Return the live LXC instance so the script can place it in an eligible zone, move it, change its settings or delete it at runtime. Use the same construction and validation rules for loaded and script-created objects. Runtime changes belong to the match and leave the saved design untouched.

## Designer controls

- Keep the main menu for global actions such as Save Layout, Delete Object and view controls. Put tools specific to a type of content in its right-hand tab.
- The side tabs are Profiles, Decks, Card Filters, Phases, Turns and Rounds. Tabs wrap into rows as the pane narrows. Drag tabs to rearrange them for this session. Save left and right pane widths and the Objects/Properties divider in local Studio settings and restore within the available window space.
- Duplicate suggests a name and selects the copy. Shared Table and Setup stay unique. Copy profile limits, turn assignment, placements, local links, access and object scripts. Explicit self grants refer to the new profile. Keep external references and shared definitions. Do not add round slots. Copy deck and filter rules into independent definitions. Copy phase notes and handlers with a new ID. Copy turn order with references to the same phases.

## Game file
- Architect is in alpha. Backward compatibility is not a design goal. Use one current schema without migrations or fallback readers. Reset Architect replaces the game's Architect data with the current template after confirmation.
- Grid holds the editor settings. Table holds the shared root and its placements. Profiles holds only player templates. Both kinds of area use local object indices and the same game-wide deck recipes.

- Keep the game manifest and missing-file setup on the same starter file, `Docs/Templates/Architect.lua`. Update the template with every schema change and verify that a fresh layout opens unchanged.
- The file returns a readable data table. Use double-quoted strings, unsigned integers, and ordered lists of named records. Use 0 and 1 for switches. The parser accepts data only. Avoid comments, expressions and functions.
- Player objects start with Player, Game and OutOfGame. Parent references use one-based object positions within the profile. Source links can also identify a different profile. Parents precede children. Recipe indices refer to the shared Decks list, with zero for an unassigned placement.
- Keep any separate INI preferences human-readable with [Architect] for global settings and dotted subsections for related settings. Avoid packing the design into an encoded string.

## Runtime objects

Every runtime object the Engine creates from an Architect definition must be an instance of an LXC class within the LuaEx framework. Game scripts and event handlers must receive the live instance, including for objects created during play. Plain Lua tables may store layout data but cannot stand in for live objects.

## Object events

- Double-click an unlocked placement on the canvas or choose Edit Code from the tree or canvas context menu. The left list includes common lifecycle callbacks and actions specific to the placement. An asterisk marks a handler with code. Enter the callback body using the parameters displayed above it.
- General holds the object’s callbacks, including OnSetup. Use nPhaseID in OnPhaseStart or OnPhaseEnd to target one phase. Only show a phase tab for previously saved object code. Clearing both bodies and saving removes the tab on reopening.
- Each placement stores its own Settings[1].Handlers sorted by event key. Each entry has Event, an optional PhaseID, and an ordered Body of Base64 chunks up to 4096 characters each. Phase definitions hold their own Handlers. Omit empty handler lists, including on the starter layout. Only phase identity and execution order belong in the global Events record.
- Switching tabs keeps drafts in memory. Save or the configured Save shortcut (Ctrl+S by default) checks syntax and saves the entire layout. Close prompts about remaining edits. Saving and checking callback bodies never runs them.
- Event Order lists shared objects first, followed by each profile in saved order and its placements in layout order. Drag to change Default or an individual lifecycle event. Phase start and end can each override this order for one phase. Reset to Default removes only the selected override. A phase inherits its event order, an event inherits Default, and Default inherits layout order.
- Placements keep their handlers across renames and moves. Each profile entry represents all its live instances in seat order. A shared placement has one instance. Deleted objects drop out. Newly added objects follow existing explicitly ordered entries.
- Planned runtime behavior creates all initial instances before dispatching OnCreate, then runs OnSetup once per instance before turn one. Mid-game creation fires OnCreate without restarting Setup. Before callbacks may return false to reject an action. On callbacks observe completed actions. Engine dispatch remains pending.
- OnPhaseStart and OnPhaseEnd receive the object, persistent numeric phase ID and active player. PhaseID.ID1 identifies the initial Setup phase. Renaming a phase preserves its ID.

## Card rules and abilities

Card Rules and Abilities manages event definitions, reusable abilities, individual card responses, explicit column mappings, resolvers and game defaults. Permanent hooks remain available with editable bodies. Custom names, typed parameters, optional defaults, final varargs, return declarations and descriptions feed the script editors. A custom event can also have ordered object listeners. The built-in card handlers are distinct from object handlers with similar names.

Store the game-wide rule records under Grid[1].Rules with bounded Base64 code chunks. If clock, event order and rounds coexist, store the round with the event order to respect the eight-field root limit. A draft stays separate until validation and layout save succeed. Card links use set ID and exact name. Require explicit repair of missing or ambiguous names. Only read columns chosen by the designer. Never evaluate card text.

The preview simulates submission and resolution for one incident. Manual rows precede mapped rows. Immediate effects bypass pending work. Independent roots have no relative order. Nested resolvers take one place in the parent and drain before it continues. Check for parent cycles. Use a single budget across branches, initially 50. A stack defaults to last in first out after passes. A queue defaults to first in first out automatically.

### Pending Engine work

Keep the game, round, turn, phase and stage hierarchy fixed. Collect legal targets before opening responses. Resolve only when the configured policy permits. Revalidate targets, reject invalid plays by default, report cancellation separately and fire outcome events only for completed changes. Keep eligibility and private information specific to the viewer. Respect the host's ordering and use seat order for ties. Persist pending actions with the match by default. Change modes only while empty. Log and stop on errors by default. Enforce chain limits across callbacks and log the card and event path. Actual dispatch, conditions, costs, movement, priority, response windows, history and restoration require Engine execution.

## Engine Scripts and event sequence

- Engine Scripts opens the Engine Script Editor. Architect restores missing built-ins as empty Lua files under the game's Scripts/Engine folder. Names and order are fixed. Save writes script drafts separately from the layout. Custom file actions take effect immediately. Store custom files in Custom and their order in LoadOrder.lua. Older Scripts/Architect files stay on disk outside this editor.
- Planned Engine startup will load Definitions (Constants, Globals, Functions), Engine, Game, Players and Session in fixed order, then Custom Scripts in the designer's saved order. Register callbacks during loading. Invoke OnStartup only after loading finishes. Expose game start, end, win, loss and draw separately from individual player outcomes. Include join, leave, disconnect, reconnect, elimination, pause, resume, save, load and shutdown hooks. Turn and phase boundaries also have global callbacks.
- At each OnPhaseStart and OnPhaseEnd, dispatch the global handler first, the current phase handler second and object handlers third. Object order follows Event Order. For each object use the phase-specific override if present, otherwise General. Never run both object bodies for one boundary. This order is the design contract. Engine dispatch is pending.
- Example: at the start of Draw, update a global turn log, then run the Draw phase rule, then let objects react. A deck can check nPhaseID in General to react only to Draw. OnSetup and the Setup phase's OnPhaseStart are separate events.

## Table View and previews

Use the standalone Table View to test seat counts and footprints without drawing card faces. The map fits the shared contents with padding and omits an empty shared area. Home, Back, Overview and seat focus move the camera. Global Test and Single Seat Test reopen the saved Architect.lua for player setup. Pass the file path, counts in profile order, viewer (zero for global), and game title to Studio's bundled Engine. The Engine reads the file again at launch. Neither test saves the working layout or creates a package. Table View continues to show the working layout.

The development view uses one continuous wood surface. Only explicit Display Text appears on a placement. Internal names stay in the editor. A zone owns optional material, color, texture key, roughness percentage, thickness and elevation overrides. Keep these with the visual settings record separate from permissions and pile links. Dice retain their specific finish, marks and pool inheritance. Shared settings belong to Architect classes. Leave CoG unchanged.

Future room controls should let the designer choose the room, edit its details and table finish, position one or more lights, and add emissive surfaces such as small indicator lamps. Preserve a legible overhead view and allow a tilted camera. Keep physical objects in 3D even during animation. A designer should eventually be able to lift and spin a card on an event while preserving ownership and face visibility.

Global Test allows changes of viewpoint. Single Seat Test fixes the home seat. Per-card rendering, visibility enforcement, game scripts and match actions remain future work. Use the editing canvas for sample artwork and physical dice previews.

## Left off here — rounds (next session)

- Add game-wide `OnRoundStart` and `OnRoundEnd` events under Engine Scripts > Game. Fire each once per round.
- Let the designer choose which profiles take turns, in what order, and how many players in each profile must finish their turns. Include an **all players in this profile** option that uses the actual player count for the match.
- In Run Bun!, every Bun takes a turn, then every Dog takes a turn. The round ends when the last Dog finishes. Three Buns and one Dog take four turns per round. Seven Buns and one Dog take eight.

## Phases

### Planned stages

- Break every phase into one or more ordered stages. Provide authoring for both phase code and stage code.
- Plan OnStageStart and OnStageEnd with the stage ID. Consider a phase-level OnStageChanged callback. Decide the final names, callback owners, arguments and ordering before implementing them.
- The first playable milestone is to load a game, create players and card instances, run Setup and draw cards into hands.

Double-click a phase to open the Phase Editor at its tab. Each phase has designer notes and OnPhaseStart and OnPhaseEnd bodies receiving nPhaseID and oPlayer. Both code dialogs share Find, Theme, Font size, Options and the Architect Reference. Save checks all tabs together and writes the layout. Close prompts if drafts remain. Removing a phase drops its own code and all placement overrides for its ID.

### Existing phase rules

- Every game starts with exactly one required Setup phase. The Engine must enter Setup once before the first turn even when it contains no actions. Skip Setup on every turn, including turn one. Resuming a game after Setup must never run it again.
- Setup stays first. Its name and timing are fixed. Designers can edit its notes. The default All phases turn uses recurring phases in library order. Notes are descriptive only.
- Each profile may select a named turn. Grid[1].Turns holds named sequences of persistent phase IDs. Profile Turn is a one-based reference into that list. Resolve from the acting profile after applying the existing round order. A phase can be reused or repeated. Reject removal of assigned turns and referenced phases. Table View shows the resulting order. Gameplay execution remains pending.
- Use SVG action buttons with tooltips and accessible names on Profiles, Decks and Phases. Standard dialog confirmations may keep text. Show the active profile in brackets above the object tree.
- Confirm deletions. Keep at least one profile and block removal of recipes assigned in any profile.

## Time and Calendar

Open **Time and Calendar** with the toolbar clock. The clock starts disabled for new games. Architect saves settings and event bodies and shows a running sample. Timers, automatic advances and runtime event dispatch below describe planned Engine behavior.

### Clock and calendar settings

- Choose **Automatic** to start with play, **Manual** to wait for a script to start the clock, or **Turn-based** to advance only on explicit instructions or configured game events.
- Set the starting date and time. Choose how much game time one real second advances. The game second is the base unit. Changing the tick rate does not redefine the calendar.
- Default to **Gregorian** with standard time, continuous weeks, variable month lengths and leap years. **Custom** lets designers define unit names and rollover counts from seconds through centuries, including decimal divisions. A minute can contain 15 game seconds.
- In Custom, configure days per week, weekday and month names, months per year, years per century and optional leap rules. Choose fixed weeks per month or set each month's length in days and let weeks cross month boundaries.
- Configure automatic pauses independently for menus, suspension, animations, player decisions and specific phases. Visibility is independent of ticking and pausing.

### Events and timers

Offer a callback for every interval change, including hidden units. Use **Event Order** for optional ordering of simultaneous changes. **Reset to Default** restores smallest interval first. Let designers choose how to handle jumps through multiple intervals. Default to firing every crossed event in order, with options to combine repeats or skip them.

Allow automatic advances at the start or end of a turn, phase or stage. Specify an amount and unit for each advance. Expose the same operation to scripts through `CFE.Time.advance`, including an optional designer override.

Support multiple named countdowns, stopwatches, one-time alarms and recurring alarms. Give each its own game-time or real-time source, callbacks and optional display.

### Display and preview

Show any combination of units in any order, or hide the entire display. Offer custom labels, separators, leading zeros, suppression of zero values and 12- or 24-hour formatting. Limit the font picker to the current game's Fonts folder. Provide size, color and a live preview in Architect.

## Shared Table
- Select Shared Table in the Profiles tab to edit the single Table Zone. It has no seats, player limits or required child zones. Its placements exist once per game, even if a player profile has no seats in the preview.
- Right-click a placement and open Access and Targeting. Choose Profiles independently for each permission and check one or more player profiles. Each matching seat qualifies regardless of seat number or alliance. Permissions apply to the placement itself. Giving draw access does not reveal hidden faces.
- Store profile audiences as lists of records with a Profile name. Rename updates all matching references. Remove grants before deleting a referenced profile.
- Both previews show the shared area once when it contains placements. A seat sees face-up cards according to View. Global All seats shows all face-up cards. The Engine is responsible for gameplay actions and enforcement.

## DMZs

- Add a DMZ to a container on the Shared Table or in a player profile. Its hatched rectangle marks space unavailable for play. It has a name and parent-relative bounds. Designers can move, resize, reparent, pin, lock or delete it.
- A DMZ accepts no children, card contents, discard links or targeting grants. Its exclusion takes precedence over an overlapping placement during play. Editing remains available so a designer can adjust the layout.
- Engine table assembly treats unused gaps between player areas as implicit DMZs. Shared play areas remain usable. Both kinds block gameplay selection, targeting, placement and drops. Dice traversal remains undecided.

## Player profiles

- A Profile defines the play area for one role. Multiple seats can use the same profile. One profile can serve all players in a symmetric game.
- Use the Profiles tab to create, select or rename a profile. Switching profiles retains unsaved edits. The game shares deck recipes, grid settings and zoom rate. Each profile owns its zone hierarchy, deck placements, discard links and placed dice.
- Set the minimum and maximum players for each profile. A minimum of zero makes a role optional. New profiles allow 0 through 99 players, with a maximum of at least one. The game minimum is the sum of profile minimums, with at least one player. The game maximum is the sum of profile maximums, capped at 99. Required seats cannot exceed 99.
- The Engine will arrange seats using the player count and alliances, keeping allies adjacent and opponents across from each other when possible. Gaps between player zones are unavailable for placement. Whether rolling dice can cross gaps remains open.
- Placed dice can remain on the board to track state. Pools and rolls are planned below.

## Dice pools and rolls

Architect stores a DicePool zone with die placements as children. Appearance and membership survive saves and profile copies. Local preview uses the existing physics in the surrounding zone. Click a pool for all unlocked members or request a count, side count and signed modifier from the context menu. A preview request accepts 1 through 50 dice and a modifier of up to six digits. One roll runs per canvas. The return delay defaults to five seconds and zero returns immediately. After twelve seconds without a valid landing, flag the unresolved dice for a manual reroll. Preview positions, reservations and temporary dice never enter the layout.

Engine execution, networking and match persistence remain planned. The API entries describe the contract. Author pool callbacks in Edit Code. BeforePoolRoll can decline a request. OnRerollRequired reports unresolved dice. OnRollComplete and OnRollCancelled are mutually exclusive. OnReturnToPool applies to the pool and returning die.

- A Dice Pool is an optional home for individual dice. Designers can populate it in Architect. Scripts can create pools at startup or during play, add and remove dice, enumerate members and keep references to individual dice. Give each die a stable identity and a descriptive, editable default name based on pool, die type and number.
- A die keeps its own default colors, markings and material. Inherit Pool Settings starts on and uses the current pool's appearance without overwriting the die's settings. Switching it off or leaving the pool restores the die's own appearance. Throwing a die does not end its membership.
- Allow manual return of individual dice or the entire pool. A pool's return delay is in seconds. Use -1 for manual return only. Start the delay after settling and hold returns while the roll is unresolved. Preserve the rolled face on return.
- A Roll is an independent, temporary LXC object. A script can request a group of dice and a modifier, such as two D6 plus five. Selecting an eligible pool supplies available matching dice. Reserve each die for one active roll only. Create temporary dice for any shortage, using the pool's appearance. Without a pool, supply the entire roll temporarily.
- When a die cannot settle validly, show Reroll Required and highlight the invalid dice. Keep the other results and reservations. Repeat within the original roll until valid. Before finalization, allow scripts to keep, discard, adjust or reroll individual results.
- Apply modifiers once and capture the individual results, adjustments and total independently of the dice. Fire completion exactly once and deliver the result before destroying temporary dice. Release reservations. On cancellation, release reservations and destroy temporary dice without firing completion.
- The multiplayer host determines authoritative results. Save and restore unfinished rolls, reservations, valid results and outstanding rerolls without replaying completed effects. Designers can customize gameplay policies while the Engine protects exclusive reservations and single completion.

### Server authority and request limits

Clients request all gameplay actions, including rolls. Before applying a change, the server verifies the sender, turn or response rights, ownership, permissions, targets and current game state. It sends rejection reasons to the requester and distributes accepted results only to authorized viewers. Client previews have no authority over outcomes.

Enforce configurable per-player request rates and burst allowances before running scripts or physics. Drop excess requests, disconnect severe or sustained flooders, apply a reconnect cooldown and record a bounded incident summary. Network-level protection against distributed traffic belongs upstream.

## Player coordinates

- The Player Zone is the root of each profile. New layouts use a 1600 by 1000 build size. The Game Zone occupies (0, 0) through a width of 1500 and height of 1000. The Out of Game Zone starts at (1500, 0) and fills the rightmost 100 units. There are no gutters. Previously saved rectangles take precedence.
- A designer can use a tall, square or wide player area. Shrink or move children first when reducing a parent's size. Children must fit inside the parent.
- Store integer X, Y, width and height in logical units relative to the parent. The Player Zone's top left is the canvas origin. Keep the build size and original coordinates for eventual export. Fit the player area proportionally at runtime and apply its offset once. Preserve proportions on different display shapes.
- The Architect Zone extends CoGZone. CoG owns the parent and child links. Containment, visual stacking and attachments are separate decisions. Overlap alone does not attach objects.

## Editing

- Pin fixes an object's position and size relative to its parent. It stays selectable. Unpin before dragging, resizing, changing its parent or assigning a recipe that changes the footprint. Moving the parent still carries its contents.
- Lock passes canvas clicks through to the next available object, including right-clicks and die pickup. Use the Objects tree to unlock. Children keep their own states. Lock alone leaves tree and Properties editing available.
- Pin and Lock can be combined. The tree shows both states beside the name. Save Layout retains them per placement. Pinned dice may still roll temporarily without changing the saved placement.

- Right-click an object in the tree or canvas for the same commands. Rename edits the Name field. Containers also offer Add Zone, Add Deck and Add Discard. Delete works from Edit, the context menu or the configurable Architect shortcut with tree or canvas focus. Confirm to remove a placement. Move children first. The shared root and the three starting player zones are protected. Removing a placement keeps its recipe and clears its incoming discard links. A warning identifies any destination losing its last restriction.

- The Objects tree and canvas share a selection. Properties edits are exact. The selected outline, edge and corner handles, and upper-right move grip sit above the artwork. Selection leaves the drawing order intact. Use the tree to select a covered object.
- Drag to move, or drag an edge or corner to resize. Nearby sibling and parent edges attract within six screen pixels, even with grid snapping off. Edge alignment takes precedence over grid rounding. Hold Shift during the drag to bypass both. Containment still applies.
- Show Grid and Snap to Grid are independent. The grid starts at the player origin. Defaults are visible, snapping off and 40 units between points. Dense grids omit some dots at low zoom without changing the snapping interval.
- Wheel scrolls vertically, Shift-wheel horizontally and Ctrl-wheel zooms around the pointer. Scrollbars appear on overflow. View offers zoom in, zoom out and fit. The separate Architect Options window adjusts grid spacing and zoom rate. The default zoom step is 25 percent.
- Save Layout writes all profiles and shared recipes to `Architect.lua` at the game root. The editor ignores the earlier packed settings. Close and reopen Architect to read external changes. Saving checks the original file for conflicts and leaves outside edits intact. Switching card sets keeps the same game layout. View zoom and scroll offsets are temporary. Window placement uses Studio's window settings.

## Objects and next decisions

Double-click a tree label to select its Name field. Drop a placement on the middle of a zone row to move it with its children. Drop on the top or bottom edge of a row to insert before or after that sibling. Restore rejected moves and display the reason in the status bar. Dropping on the current parent moves it to the end. Moves preserve table coordinates where possible and clamp to fit. An oversized placement must be resized first. The three starting zones stay anchored. Dice and deck placements cannot contain children.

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

- Deck and Discard both extend DeckPlacement. Create them separately from the toolbar or object menu. The Decks tab lists reusable recipes and placed piles separately. Selecting a placement opens its area. Editing a recipe affects all placements using it.
- Save card sets before opening the builder. Add Card uses a set ID and exact card name. Renamed or ambiguous source cards require updating the line. Add Random uses the whole set or an exact column match. Each line draws independently, without replacement unless Allow repeats is checked. Combine lines from multiple sets.
- Double-click a starting recipe line to change quantity. All matching cards stores the filter and includes every match when built.
- A Deck can have a starting recipe. A Discard always starts empty. Both have independent facing, source permissions and an optional Card Filter. Filters never add starting cards or constrain the starting recipe.
- Accept From is the only editable direction. Send To derives destinations from those checklists, including unrestricted piles and eligible cross-profile hand references. Filters and access permissions still apply.
- Architect previews a temporary build per assigned recipe. CoG peek reads the last card without drawing it. The Studio CLI renders both sides from saved game data into temporary storage. This runs the game's card scripts. Flipping and moving reuse that sample. Editing a recipe or reopening Architect can change random draws. A missing CLI or unsuccessful render leaves a labeled placeholder.
- Architect Options opens as a modal dialog centered over Architect.
- Both piles can restrict incoming sources. An empty checklist permits any source. Otherwise the source must be checked. Shared Table piles can reference specific profile Hands. Source links survive renames. By default the last assigned source deck determines discard size. Hands do not set size.
- A Discard may link to one Deck under the same parent, independently of card access. Match Size overrides source sizing. Snap aligns the centers along the chosen edge and follows movement and recipe resizing. Gap is measured between edges in board units. Both features start off. Reject changes that break containment or move a pinned placement. Clear the link before separating the pair or deleting the deck.
- Deck, Hand and Fan expose Minimum Cards (0) and Maximum Cards (-1). The thresholds affect events only. A disabled threshold (-1) never fires. Keep spread capacity and selection limits independent. Settings[2] stores nondefault thresholds with "Off" for disabled values, or the discard layout link with a local deck index, size flag, side and gap.
- Planned Engine behavior compares counts before and after each change. OnEmpty fires once for previous > minimum and current <= minimum. OnFull fires once for previous < maximum and current >= maximum. Returning across a threshold rearms it. BeforePlace and BeforeRemove can enforce game rules.
- Planned LXC instance queries getCount, getMin and getMax return the actual count and configured thresholds. isEmpty checks zero even when the minimum is disabled. isAtMin and isFull check at or below the enabled minimum and at or above the enabled maximum respectively. Each returns false when its threshold is disabled. The gameplay API declarations are stubs.
- Use the same builder for Card Filters. Select named cards or allow all matches for a saved set and field filter. Any matching line qualifies a card. An unassigned filter allows any card. An assigned filter with no matches allows none.
- During play, check action permissions, source and every incoming card before moving any of them. Reject the entire move if one card fails. The Engine must enforce these checks.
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


## Card Editor and Play Areas

Engine Scripts, Event Order, Card Rules and Abilities, and Card Editor share a toolbar group. Delete stays in the object context menu and the tree and canvas key bindings.

The Card Editor uses one draft for all sets and cards. The compact card list sorts by set name and then by card name. Event tabs expose built-in and designer events. Editing the first response creates its binding. Browsing an unused tab creates none. The editor scopes the visible responses by set ID, unique card name and event while retaining the other rows in their original order. Mapped fields inherit Studio data until individually overridden. Overrides follow the mapping's column signature. Restore the values before changing the source mapping. Saving uses the layout transaction.

Every instance event has an implicit required first parameter named `this`. It identifies the live LXC receiver. Additional payload parameters follow it. Ability functions keep their declared signatures. The editor validates these declarations and the Engine must supply the receiver when dispatching handlers.

A Play Area is an empty resizable placement. Area settings control wrapping, optional capacity, guides, stack acceptance and offsets. Cards can inherit or override individual stacking fields. Decorative borders belong to the enclosing Zone. Guide visibility leaves permissions and card visibility unchanged.

## Next step — game-defined APIs

Trace how a designer can define an API for one game in Card Forge Studio today. Document the existing workflow if present and identify any missing pieces. Determine which game functions, types and signatures Architect can reuse for scripts, validation, reference and autocomplete, which require Engine support, and which must stay in Studio. Keep authoring tools and local file access outside gameplay scripts. Decide how definitions are shared before implementing a new API.

For built-in card events, `this` identifies the receiver and `other` identifies the event card. They may refer to the same instance. Keep these role names lowercase.
