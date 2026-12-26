# Paint by numbers in the browser

A small web page for painting a paint-by-numbers picture on screen. It is an early trial, kept in one
file: there is nothing to install or build, and it needs no server. The page works entirely in your
browser and uploads nothing.

## Use it

1. Download `index.html` and open it in a browser. It was tested in Chrome on Windows.
2. Choose **Open kit...**, or drop a kit file on the window.
3. Pick a colour in the palette, then click the regions with its number.

| To | Do this |
|---|---|
| Zoom | Turn the mouse wheel, or use **+** and **-**. **Fit** shows the whole picture. |
| Move the picture | Drag it. |
| Paint a region | Click it. If the selected colour is wrong, the region blinks red and stays unpainted. |
| Find the regions of a colour | Turn on **Highlight**. |
| Paint all regions of a colour | Choose **Fill colour**. |
| Paint everything | Choose **Fill entire picture**. |
| See the painting without lines and numbers | Turn on **Preview**. Unpainted regions are white in it. |
| Keep the result | Choose **Save picture** once everything except the grey areas is painted. It saves a PNG without lines or numbers. |
| Paint on paper | Choose **Print instructions**. It prints the template and the recipes for mixing the paints, one page each. Untick **with colour swatches** to print the recipes without them. |

Small regions show their number once you zoom in. Hovering over a region also shows its number, at the
bottom of the window.

## Good to know

- There is no undo, and reloading the page starts the picture over.
- On the printed template, regions too small for a readable number have none. The page tells you how many
  there are.
- Browsers limit the size of a picture. A kit with more than about 268 million pixels is saved at the
  largest size that fits.

## Kit files

A kit is a JSON file with the regions of a picture, the curves around them and the paints to use. The
page reads versions 2 and 3 of the `paint-kit` format. Kits are made from photos by a separate program
that is not published, and this repository has no sample kit yet.
