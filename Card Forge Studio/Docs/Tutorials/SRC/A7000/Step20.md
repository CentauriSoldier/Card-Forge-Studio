# Use separate callbacks

Open DrawBack.lua through the card set's source editor. Keep the returned callback structure used by Draw.lua, but put the back's drawing calls inside this separate file.

For a shared back, begin with a full-card background and one image or label. For a row-specific back, add a value such as the card name and check two different rows. Save the script before reviewing the back preview.

Do not swap the filenames as a way to switch the visible face. Use the preview's face selection so each file keeps its intended role. A blank back can simply mean the starter callback is still empty; inspect that before changing export settings.

![DrawBack.lua contains the separate back callback. Run Bun! uses the row's Deck to choose the back artwork.](/BackSource.png)
