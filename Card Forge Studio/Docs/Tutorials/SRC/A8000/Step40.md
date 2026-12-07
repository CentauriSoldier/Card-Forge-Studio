# Share dependencies too

Save the helper and every caller before packaging the project. An unsaved editor buffer cannot be included in a package of files from disk.

Review what the helper itself depends on. A small pure formatter needs only its Lua file; a helper that loads artwork or another module needs those resources too. Use relative project paths throughout.

When a helper changes, test representative callers, including different card sets if they share it. A change that fixes one set can alter another set's labels. Use a small imported test project when checking an editable package rather than assuming the package will behave exactly like the original environment.
