# Respect processing order

The example reads `tRow.Cost`, which is the source value. It does not depend on whether Cost has already been processed.

Use the supplied final-value lookup only when you intentionally need another column's processed result. Columns are processed in their stored header order. A lookup cannot calculate a later column for you; before that column has been processed, there is no completed value to retrieve.

Avoid circular dependencies such as Total needing Discount while Discount needs Total. Put shared calculations in a helper or derive both from source inputs. This makes the result understandable without relying on the order in which you happened to edit cells.

The row view is read-only. Return the result for the current cell instead of trying to assign another value into tRow.
