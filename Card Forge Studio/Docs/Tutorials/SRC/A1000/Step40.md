# Save a trustworthy source

Save Base Data after changing rows. Column names and values belong to the data, while column-control settings are stored separately in Columns.csv. Changing a type does not translate existing values into the new representation.

Before changing a column used by a script, find its references. Renaming Artwork to Portrait, for example, also changes what your drawing code must read. Card Forge Studio cannot infer every intended replacement inside arbitrary Lua text.

Keep a copy before making a broad schema change. Check several rows afterward, including a blank and an unusual value, then compare Final Data and the rendered cards. The goal is a reliable source table that future edits can build on, not just one row that happens to render successfully.
