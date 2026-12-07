# Remember bundled dependencies

A standalone card set package may include a dependency folder containing resources it needs from its original game. Card Forge Studio's resource-root lookup supports that case.

This means a drawing script should ask the existing system for resources rather than constructing the original game's absolute location. The same principle applies to reusable imports: a portable module path can be resolved against the set's resource context.

After importing an editable set, inspect it in its new game before distributing output. Confirm its saved styles, artwork, and helper files are available. Packaging copies project resources; it cannot make an unrecorded file elsewhere on your disk into a reliable dependency.

Keep the dependency material with the imported set. Removing it because it resembles files in another game can break a set that still resolves resources there.
