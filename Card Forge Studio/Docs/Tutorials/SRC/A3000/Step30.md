# Understand the checks

The cell editor checks syntax before accepting code. Syntax is only the first check: a valid chunk must return a function, and that function must run successfully.

For example, a chunk that directly returns the string Hello has valid Lua syntax but fails the expected contract. A returned function can also fail later when it tries to use a missing value. Those processing failures produce an **ERROR** marker and a warning rather than a usable result.

Read the reported error, reopen the cell, and correct that specific problem. Begin with the working greeting example again if necessary. Do not assume COMPILED proves that the value is suitable for every drawing call: a function can successfully return a table where your text code expects a string.
