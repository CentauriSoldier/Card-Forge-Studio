# Review shared and individual backs

Review the back using more than one card. For a shared design, changing rows should not introduce accidental card-specific text. For individual backs, verify that each back follows the same selected row as its front.

The exporter also distinguishes a shared back from per-card backs. A shared-back export needs a row context even when the design mostly ignores card data. Its options let you use the first exported row or an explicit row.

If your nominally shared DrawBack.lua reads Name or another changing field, the chosen shared-back row affects the result. Either remove that dependency from a truly common design or intentionally choose the row that supplies the shared artwork.
