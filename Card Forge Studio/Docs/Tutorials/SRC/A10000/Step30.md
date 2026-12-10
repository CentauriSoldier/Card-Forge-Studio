# Match an atlas target

For Atlas output, choose the metadata target that matches the consuming program. The current choices include the generic CFS format and LÖVE 11.5. Do not assume one target's metadata is interchangeable with another's.

Review page size and padding. Cards are packed as complete rectangles rather than rotated or trimmed sprites. The exporter also duplicates edge pixels into a small border to help avoid sampling neighboring artwork.

Run a small atlas export and inspect its metadata alongside the sheet. Confirm how the consuming tool locates each card and handles any additional pages. An atlas is useful when that tool can read the layout; it is not automatically a printable arrangement of card fronts and backs.

![Atlas options show the metadata target, page dimensions, edge padding, output scale, and face choices before an export runs.](/AtlasOptions.png)
