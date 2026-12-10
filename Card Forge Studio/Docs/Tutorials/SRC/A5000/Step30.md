# Add readable text

Add this line inside the callback, after the image call and before the closing end:

~~~lua
Forge.DrawText("TITLE", 300, 75, tostring(_tRow.Name), true, true);
~~~

The first argument selects the saved TITLE style. The next two coordinates place the title near the top-center of the practice card. The final two true values request horizontal and vertical centering around that point.

Save and select both practice cards. Their names should change while the layout remains the same. If the style cannot be found, inspect its saved name rather than changing coordinates.

Plain Forge.DrawText does not automatically fit a long title into an arbitrary rectangle. Test longer text and adjust the style or use an appropriate text-layout API deliberately; do not assume that a label fitting Scout will fit every name.

![A more advanced Run Bun! example measures text and applies a scale before drawing. It illustrates why fitting text needs deliberate layout logic beyond choosing a coordinate.](/DrawingText.png)
