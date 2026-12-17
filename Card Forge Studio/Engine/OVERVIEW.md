# Card Forge Engine

## The playing experience

Players should be able to follow a card from the deck into a hand, inspect it comfortably, and see and hear what happens when it enters play. The table should remain readable through every camera move and effect. Each game should have its own visual and musical identity.

This overview describes the intended experience. See [DESIGN.md](DESIGN.md) for implementation status and technical decisions. Architect provides the 2D authoring surface. Engine presents that design as a 3D table using OpenGL.

## Camera and hands

Start at the player's seat. The default camera controls include pan, zoom, elevation, orbit, tilt and roll. **Home** restores the seat's original framing, zoom and orientation from anywhere on the board.

Keep the local hand anchored on screen while the camera moves. Show the other hands in the 3D scene. A player looking across the table sees card backs. Moving behind another seat reveals a plain, neutral surface wherever the player lacks permission to see a face. The same visibility rules apply to the local hand when the game conceals it from its owner.

## Inspection and privacy

Hovering over a visible card opens a sharp, enlarged view of the complete card. Keep it within the screen and clear of the pointer. Moving between cards should update the preview without flicker. Moving away dismisses it.

Camera position never grants access. Determine what the viewer may see before preparing graphics, inspection details, effects or sounds. For a concealed card, use only its permitted public appearance. Keep private faces, names and identifying cues out of the viewer's presentation data. A permitted private peek affects only that viewer and ends when permission expires.

## Motion, effects and sound

Coordinate motion, visual effects and audio around the same action. During a draw, the card leaves the deck, travels to the hand and settles as neighboring cards make room. Sync the draw sound with the card leaving the deck. Keep the destination clear even when several cards move in succession.

Ship one default sound for each common action, including dealing, drawing, shuffling, flipping, playing, discarding and rolling dice. Designers can replace each default for the game and add sounds for custom actions.

### Event properties in Architect

In the object viewer's **Properties** pane, provide an **Event** dropdown listing the selected object's events. Show only the properties relevant to the chosen event directly below the dropdown. Keep each event's values independent when switching events or objects.

For a deck's **OnDraw** event, show **Sound effect** and **Relative volume**. Designers can type a game-relative path or browse for an audio file without writing a script. Choosing a file changes the draw sound for that deck alone. Clearing the field restores the game's draw sound, which defaults to the built-in cue.

Place a **Browse (…)** button beside the field and open the file picker in the current game's folder. Apply the same validation to typed and selected paths. Resolve the file's actual location, including any linked folders. If it falls outside the game folder, keep the previous value and show “Can't add this sound. Choose a file inside the current game folder.” For a valid selection, convert the absolute path to a path relative to the game root. Display and save only that relative path so the game remains portable.

Play one cue per action. An object override replaces the default. A rejected draw stays silent. If a custom file is missing, fall back to the default when available and let the action complete.

### Relative volume in Architect

Architect's Properties pane shows a 0–100% **Relative volume** slider and a numeric input side by side for events with sound. Editing either updates the other immediately. Architect saves the value with the object's event.

During playback, Engine applies the saved value within the event's audio channel. Each main channel has its own volume under a single master volume. The event authoring controls belong exclusively to Architect.

At 100% the event plays at the full level allowed by its channel and the master. At 0% only that event's sound is silent. The action still runs. Changing the master or channel volume preserves the designer's event settings.

Allow designers to define effects for an action across the game and customize them for an individual card. Support effects focused on a card or target as well as effects spanning the whole table. Let designers choose whether a card adds to or replaces the general effect. Keep important state changes readable throughout.

## First presentation review

- Move the camera behind an opposing hand during a draw. Check both surfaces, the hover preview and the sound for unintended clues.
- Keep the local hand accessible throughout the camera move. Press Home and verify that the original seat view returns.
- Draw several cards, inspect each one and play a card. Check that movement stays smooth, artwork remains legible and each sound matches the visible action.
- Replace a default sound, add a custom action cue and try a card-specific effect alongside a table-wide effect. Verify that the underlying game result stays the same.
