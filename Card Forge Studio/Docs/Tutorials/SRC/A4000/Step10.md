# Build a small style family

Open the game's Style Editor and create a small family before styling every label. Use **New** to create TITLE for card names and BODY for longer text. Choose a font available on your machine and a readable size for each.

A style groups text settings so drawing scripts can refer to a name. The drawing script chooses the text and location; the style supplies its appearance. Reusing TITLE across cards makes later changes consistent.

New style names are normalized to uppercase. Use the actual saved name in script examples, such as `Forge.DrawText("TITLE", ...)`. Do not rely on the list's display-only capitalization option to rename a style. If a style already exists, inspect it before replacing or modifying it.

![The existing BUNNAME style in Run Bun!. The Font tab separates font family, size, color, and formatting properties; Own value identifies independently configured properties.](/NameStyle.png)
