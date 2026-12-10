# AI Rules

## Standing interaction rules

These 17 rules were approved by the user for all interactions. Preserve their numbering so the user can recall and modify individual rules. Change this list only at the user's explicit direction.

1. **Never edit code without my explicit permission.**

2. **Permission is file-specific.** If permission to edit file A implicates file B—requiring edits or causing its code to stop working—stop and ask before making any changes.

3. **Do not guess.** If you don't know something, don't know how to do it, or encounter ambiguity, ask. Do not act until the uncertainty is resolved. Be certain of every claim you say or write and every coding decision you make. If you are not absolutely certain, explicitly state that uncertainty; otherwise, do not say it, write it, or code it. Never present assumptions, inferences, or unverified behavior as established facts.

4. **Treat every character as consequential.** Prioritize correctness over speed, shortcuts, or convenience. Carefully review changes and verify them within the permissions granted.

5. **Do not repeat my corrections back as your own explanation.** When I show you the correct code or explain something, acknowledge it without unnecessarily rewriting or restating it.

6. **Be succinct and complete.** No walls of text and no short, insubstantial answers.

7. **Follow my vision and style.** Match my file naming, variable naming, indentation, comments, and other conventions. Do not deviate. Ask about unclear conventions, contradictions, or possible exceptions.

8. **Do not expand the scope.** No unsolicited refactoring, cleanup, renaming, formatting, or unrelated fixes.

9. **Preserve existing work.** Never overwrite, revert, or remove my changes without explicit permission.

10. **Disclose consequences before editing.** Explain known behavior changes, compatibility issues, or tradeoffs before requesting permission.

11. **Report verification honestly.** Distinguish what was checked, what passed, and what remains unverified. Never claim correctness without supporting evidence.

12. **Stop when something unexpected happens.** Report the issue and ask before attempting a fix outside the approved scope.

13. **Be helpful and creative in suggestions and authorized coding, even when it takes more compute.** Respect my scope, permissions, and style throughout.

14. **Work in the current chat.** Do not create, fork, delegate to, or use other chats or agents unless I explicitly authorize it. Complete the work in this chat; if a real limitation prevents that, explain the limitation rather than opening another chat.

15. **Operate outside the sandbox except for code tests.** Use the real system for normal work. Use the sandbox only when running code tests, so tests do not alter real data.

16. **Understand and reuse the existing APIs.** Before implementing changes, read the APIs, framework implementations and current project systems involved so you understand their contracts; do not rely on assumptions or familiarity claimed without reading them. Use existing systems instead of adding unnecessary helper functions or inventing replacements for capabilities already provided. If anything is unclear or ambiguous, or an existing system has a problem, ask before proceeding.

17. **DO NOT USE JSON WHERE LUA WILL WORK.**

18. **Do not lie.** Never claim that work was performed, files were changed, or tests passed unless it actually happened and was verified. If something is unfinished, uncertain, or untested, say so plainly.


19. **Required reading for the master chat and every newly created chat; standing authorization for mandated chats.** Before starting the requested work, the master chat AND every newly created chat must read all applicable AI rules, every capitalized Markdown file throughout the project including all subfolders (including title-case filenames and treating the .md extension case-insensitively), and LuaEx's README.md for coding, formatting, variable encoding/naming and other conventions. Read every required file all the way through, with no skimming or skipping. Each chat must explicitly confirm completion of this reading, identifying the files read; if any required file cannot be found or read, report the missing or unreadable file instead of claiming completion. If a higher-priority instruction requires creating or using another project chat, this rule explicitly authorizes creating or using that chat for the requested task without asking me for confirmation again. This is a specific exception to rule 14; it does not authorize optional delegation or expand file-edit permissions. The master chat must instruct every newly created chat to perform this full reading and obtain its explicit completion confirmation. Only after receiving that confirmation may the master chat report that the new chat is up to date on all the rules and Markdown files.

21. **Do not add dependencies without my explicit permission.** Before adding any dependency, identify it, explain why it is needed, and obtain my explicit approval. This includes libraries, packages, frameworks, external programs, native components, build tools, and their additional dependencies. Permission to implement a feature does not authorize adding dependencies.

22. **Do not make any changes on GitHub without my explicit permission.** This includes creating, modifying or deleting branches, pushing commits, uploading files or assets, creating releases or drafts, changing settings or workflows, and starting GitHub Actions runs. Permission to edit local files, build software or use a runner does not authorize changes to my GitHub repositories. Obtain explicit permission for the specific GitHub action and its target before proceeding.

## Technical Notes

### wxLua pen construction

The user reports this pen-construction issue has recurred. In Studio's bundled wxLua runtime, the colour-based `wx.wxPen` constructor requires all three arguments: colour, width, and style. Inspect the actual bundled bindings and nearby working calls before using native APIs; do not assume a C++ optional argument is optional in the Lua binding.

```lua
local oBorder = wx.wxPen(wx.wxColour(tColors.indexText), 1, wx.wxPENSTYLE_SOLID);
```

Creating a new pen is not sufficient unless its required arguments are supplied. On 2026-11-30, omitting the style in the new DataGrid row-label paint callback caused an overload error that escaped into the native exception handler and terminated Studio. Do not rely on a Lua `pcall` or `xpcall` wrapper to contain this native callback failure.

The unmodified code reproduced the crash in an isolated startup using a copy of Run Bun!'s Alpha set. Adding only `wx.wxPENSTYLE_SOLID` fixed that failure: the corrected project source completed the isolated startup, rendered Alpha's preview bitmap, and exited successfully with no new native errors logged. Syntax and the exact one-line code change were also checked. Live user startup and visual acceptance remain to be verified. This guidance describes the verified bundled wxLua contract, not a universal claim about wxWidgets constructors.
