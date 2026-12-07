# Give assets a home

Keep shared artwork in the active game's resources, commonly under Images. Use Game > Browse to reach the real folder. For a script reading `"Images/".._tRow.Name..".png"`, Scout needs an image named Scout.png in that folder.

Alternatively, give each card an Artwork column containing a resource-relative path and have the script read it. This separates a card's displayed name from its file naming. An IMAGE column can help select the path, but it does not draw the image by itself.

Choose a convention before adding many cards and use it consistently. A relative path such as Images/Scout.png can travel with a project; a path tied to one user's drive cannot be expected to exist on another computer.

![Game > Browse opens the active game's resources. Use it to locate shared artwork rather than guessing a storage folder.](/GameMenu.png)
