# Inherit deliberately

Select an individual property that should follow another style. An inherited value refers to a style in angle brackets, such as `<BODY>`. It means “use BODY's value for this property,” not “copy every property from BODY.”

This allows TITLE to share the font family while keeping its own size. Change the shared property in BODY and the inherited property follows; an independently set property remains independent.

Keep inheritance easy to follow. A missing source style or a cycle cannot resolve to a valid value, so the editor rejects it. If you rename a style, the editor updates style-sheet inheritance references, but arbitrary drawing code and manual text that contain the old name still need review. Plan names before distributing them across many files.
