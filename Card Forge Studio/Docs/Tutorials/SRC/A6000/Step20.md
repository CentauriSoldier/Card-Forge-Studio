# Understand the virtual file system

Card Forge Studio resolves project resources through its file-system layer. In ordinary game work, the resource root is the game. DrawImage resolves a relative image path against that root.

Use forward slashes in the example paths and keep the requested file inside the resource tree. An absolute drive path or a sequence of parent-directory escapes is not a portable substitute for organizing the asset correctly.

If an image does not appear, first inspect the path supplied by the current row. Then use Browse to verify the actual filename and extension. A visible card name, an Artwork cell, and a disk filename are separate values; check the one the drawing script really uses.

This tutorial website's lesson-local /image shorthand is not a general Card Forge Studio resource-path syntax. Use the project's resource paths in card scripts.

![Run Bun! constructs set-local image paths from _pCardSet and relative Images/Components names. The source contains no user-specific drive path for this artwork.](/BackSource.png)
