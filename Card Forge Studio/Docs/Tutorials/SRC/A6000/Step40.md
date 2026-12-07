# Handle missing assets

A missing requested image uses Card Forge Studio's shared Missing.png fallback. Treat that display as a diagnostic placeholder, not artwork that was successfully loaded from the requested path.

Check the source path, extension, and actual file. A file that exists but cannot be decoded is a different problem from a missing file; read the Log for the reported failure.

Card Forge Studio keeps decoded images in an in-memory cache and checks file timestamps and sizes for changes. This avoids decoding unchanged artwork on every draw. It is automatic, not a separate persistent backup of your artwork, and there is no cache-creation step in this workflow.

After correcting an asset, redraw or reload the set and verify the intended image. Keep the original files: closing or switching work can release cached bitmaps.
