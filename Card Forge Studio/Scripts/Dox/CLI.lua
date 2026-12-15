--[[!
@fqxn CFS.CLI
@desc
<section aria-label="Card Forge Studio command line">
<h2>Card Forge Studio command line</h2>
<p>Run <code>cfs</code> in a terminal for an interactive session. Supply a command to run it once, or run <code>cfs batch FILE</code> for a sequence. The CLI reads saved game data independently of open editor windows.</p>
<p>Use <code>cfs help</code> to discover commands, <code>cfs help sets info</code> for a particular topic or <code>cfs export --help</code> for export options.</p>
<p>See <a href="#CFS.CLI.Shell">Shell</a>, <a href="#CFS.CLI.Queries">Queries</a>, <a href="#CFS.CLI.Export">Export</a> and <a href="#CFS.CLI.Batch">Batch</a>.</p>
</section>
!]]

--[[!
@fqxn CFS.CLI.Shell
@desc
<p>Start with <code>cfs</code>. Up and Down recall commands, Left and Right move the cursor, and Tab completes commands and names after <code>use game</code> or <code>use set</code>. History lasts for this session.</p>
<pre>use game "Run Bun!"
sets list
use set Utility
sets info
export --format png --row 1 --face both --out preview
exit</pre>
<p>Select a game before using <code>pwd</code>, <code>ls [PATH]</code> or <code>cd PATH</code>. Selecting a game starts at its root and clears the selected set. Selecting a set opens its folder. Use relative paths within the game. Parent paths and linked folders cannot take you outside it. Changing folders leaves the card selection unchanged.</p>
<p>Use <code>history</code> to review commands and <code>clear</code> to clear the screen.</p>
!]]

--[[!
@fqxn CFS.CLI.Queries
@desc
<pre>cfs games list
cfs sets list --game "Run Bun!"
cfs sets info --game "Run Bun!" --set Utility</pre>
<p>Lists include names and UUIDs. Use a UUID to disambiguate a name. A game can also be the absolute path to its UUID folder containing Info.ini. Set details include the saved row count and pixel dimensions.</p>
!]]

--[[!
@fqxn CFS.CLI.Export
@desc
<pre>cfs export --game "Run Bun!" --set Utility --format csv --out table
cfs export --game "Run Bun!" --set Utility --format png --face front --row 1 --out art</pre>
<p>Omit <code>--out</code> to use the saved Studio folder for this set and format. If unavailable, the CLI uses the game's <code>Exports</code> folder. A relative name creates a subfolder there, independent of <code>cd</code>. An absolute path overrides the destination for this command. Missing folders are created. Existing outputs are never overwritten.</p>
<p>Omit <code>--row</code> to export every row. Row numbers start at 1. PNG accepts <code>--face front</code>, <code>back</code> or <code>both</code>. Explicit faces produce individual images. Otherwise saved export settings apply.</p>
<p>Export runs trusted game scripts on a temporary copy of the selected set and shared game resources. Allow space for the copy and output. Scripts can still access external files.</p>
!]]

--[[!
@fqxn CFS.CLI.Batch
@desc
<p>Save shell commands without the cfs prefix, one per line. Quote names with spaces. Blank lines and lines starting with # are skipped.</p>
<pre>use game "Run Bun!"
use set Utility
export --format png --row 1 --out preview
export --format csv --out data</pre>
<p>Run <code>cfs batch playtest.txt</code> or pipe commands to <code>cfs</code>. The first error stops the batch with a nonzero exit code. Earlier output remains on disk.</p>
!]]