# Keep the drawing callback

Open Draw.lua and keep its returned drawing callback. For the practice card, this example fills the canvas and draws Scout's image in a smaller area:

~~~lua
return function(sObject, D, hDC)
    Forge.DrawRectangle(0, 0, 600, 900, Color.RGB(240, 240, 230));
    Forge.DrawImage("Images/".._tRow.Name..".png", 50, 150, 500, 600);
end
~~~

Select Scout in Base Data after saving. The image path becomes Images/Scout.png because the script uses the current name. Guardian needs Images/Guardian.png when selected.

The rectangle belongs inside the callback because Forge needs an active render target. The callback is also used for card output; do not put drawing commands at file scope. If an image is missing, Card Forge Studio can display its missing-image fallback, which does not confirm that the requested file was found.

![Run Bun! keeps drawing inside its returned callback. In this visible branch, a rectangle is painted before a frame image.](/DrawingSource.png)
