# Select colors and images

COLOR values contain four integer channels: red, green, blue, and alpha, each from 0 to 255. For example, 240,240,230,255 is an opaque pale color. Enter all four channels, or use the color picker with an explicit alpha value, then Apply.

IMAGE stores a resource-relative image path. Use its Browse control to choose a file inside the active resource folder. A file outside that folder is rejected; copy intentional project artwork into the resource tree first.

Neither control automatically changes the card. A drawing script must read the chosen value and pass an appropriate color or image path to its drawing calls. Confirm that connection with one practice row before filling the whole set.

These controls validate their representations. They do not decide whether a color is legible or an illustration is appropriate for a particular card.
