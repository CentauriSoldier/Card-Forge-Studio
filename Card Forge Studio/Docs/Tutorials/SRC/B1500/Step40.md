# Enter numbers and longer text

For a numeric entry control, use SPINNER and select INTEGER or FLOAT in Columns. Open the cell editor, enter a number, and choose Apply. INTEGER rejects fractional values; FLOAT still requires a finite number.

A blank is not zero. Enter the starting number before using the arrows; the arrows adjust a valid populated value by one. Clear returns the cell to empty, and Cancel abandons the current edit.

MULTILINE supplies a larger text editor for paragraphs or rules text. Enter the text and apply it before saving Base Data. This changes editing convenience, not the drawing layout: your drawing script still needs to handle any line breaks or wrapping appropriately.

TEXT remains suitable for simple strings. CODE is a separate execution workflow, covered in [Using code columns](#CodeColumns-Step10); do not choose it merely to make ordinary text look like code.
