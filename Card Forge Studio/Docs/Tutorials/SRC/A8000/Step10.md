# Notice useful repetition

Look for a small operation you are repeating across scripts: formatting a label, choosing text for a known value, or calculating a shared measurement. A helper is useful when it gives that operation one clear definition.

Start with a formatting function that does not draw, modify files, or depend on a particular selected card. Passing its inputs explicitly makes it easy to test with ordinary Lua.

Place shared helper files under the game's Scripts resources so Import can find them. Keep set-specific decisions in the set's script unless several sets really need the same rule. Moving every expression into a helper would make a short drawing script harder to follow.

![Use Game > Browse to reach shared Scripts resources. Edit Source opens the game's own source editor; shared helper files remain ordinary project resources.](/GameMenu.png)
