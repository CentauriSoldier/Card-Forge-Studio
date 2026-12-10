# Keep behavior manageable

Keep code-cell functions small and predictable. They run during processing, not once as a one-time setup action. Writing files or changing unrelated project state inside them can repeat the side effect when a row is processed again.

Only the first returned value is retained as the code cell's result. If several related values belong together, return one table and have the consuming code use its fields deliberately. Make sure the drawing script also handles blank or failed cells.

Move repeated logic into a shared module when multiple cells need the same behavior. The reusable-code lesson shows how to return a helper table through Import. That leaves each cell responsible for selecting its inputs instead of maintaining many slightly different copies of the same calculation.
