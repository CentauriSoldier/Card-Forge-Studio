# Give each column a job

Plan a small set of columns before adding them. In the practice set, Name identifies the card, Cost holds an entered number, and DisplayCost will hold text calculated from that number. Each column has a specific job.

Open the Columns window from Base Data and add Cost and DisplayCost. Keep both as ordinary TEXT for the row-processing exercise. A SPINNER can make entering Cost more convenient later, but a control type does not replace the need to understand the stored value.

Name is a special column: Card Forge Studio protects it against renaming and deletion, and passes its value through ordinary row processing unchanged. Keep it for card names. Use separate columns for rules text, image paths, and calculations rather than packing several unrelated values into the name.

![Run Bun! separates Name, Type, Deck, Description, Flavor, Sex, and Traits into columns. Each row supplies values for the same named fields.](/BaseRows.png)
