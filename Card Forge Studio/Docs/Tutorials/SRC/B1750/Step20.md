# Build a temporary stack

The preview can draw several rows as layers. This is useful for testing components such as a frame, an overlay, and a label together. It is most useful when those rows draw partial artwork or transparency; a fully opaque card drawn last can cover everything underneath.

Select the first row and choose **Stack**. Select another row and Stack it too. Stack order runs from bottom to top, so later entries draw over earlier entries.

Selecting an unstacked row adds a temporary preview above the stack without permanently adding it. Selecting a row already in the stack leaves that temporary preview unchanged.

This is a viewing arrangement. It does not merge source rows, rewrite Draw.lua, or create a new card in Base Data.

![Preview controls, from left: Stack, Unstack, Unstack All, and Redraw Stack. The removal controls are disabled in this capture because the stack is empty.](/StackActions.png)
