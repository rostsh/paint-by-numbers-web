# Paint by numbers in the browser

A web page for painting a paint-by-numbers picture on screen. It is an early trial: there are no accounts,
and nothing you do leaves your browser.

**Open it here: https://rostsh.github.io/paint-by-numbers-web/**

## Use it

1. Pick a picture from the catalog, which opens on your first visit. Later, **Choose a picture...** brings it
   back. If you have a kit file of your own, choose **Open kit...** in the menu instead, or drop the file on the
   window.
2. Pick a colour in the palette, then click the regions with its number.

It was tested in Chrome and Edge on Windows, with phone and tablet sizes imitated there, and in WebKit 26, the
engine of Safari. Other browsers need to be from 2024 or later.

| To | Do this |
|---|---|
| Find a picture in the catalog | Type a part of the name or artist, or choose an artist, a kind, a genre, a collection or a complexity. Collections appear once a picture belongs to one. **Gallery** and **Table** show the same pictures in two ways. In the table, a click on a heading sorts by it, and another click reverses the order. |
| Change the language | Choose English, Russian or Spanish in the menu. The page remembers it. The names of paints stay in English, as on the tubes. |
| Zoom | Turn the mouse wheel, spread two fingers, or use **Zoom in** and **Zoom out**. **Fit** shows the whole picture. |
| Move the picture | Drag it. |
| Paint a region | Click or tap it. If the selected colour is wrong, the region blinks red and stays unpainted. A finger may miss a small region of the selected colour by a little. |
| Pick the colour of a region | Right-click the region, or rest a finger on it for half a second. |
| Find the regions of a colour | Turn on **Highlight**. |
| Paint all regions of a colour | Choose **Fill colour**. |
| Paint everything | Choose **Fill entire picture** in the menu. |
| Take back a step | Choose **Undo**, or press Ctrl+Z. It covers every step since you opened the picture. |
| Begin again | Choose **Start over** in the menu. **Undo** brings the painting back. |
| Go on with a painting | Open the page: the last painting comes back as you left it. The catalog shows how much of the other pictures is painted, and picking one goes on with it. |
| Paint without the lines | Turn on **Remove lines**. The numbers stay, and so does **Highlight**. |
| See the painting without lines and numbers | Turn on **Preview**. Unpainted regions are white in it. |
| Keep the result | Choose **Save picture** in the menu once everything except the grey areas is painted. It saves a PNG without lines or numbers. |
| Paint on paper | Choose **Print...** in the menu. The template and the recipes for mixing the paints print separately, each on its own paper: A4, Letter, A3 or Tabloid. Ctrl+P opens the same window. If the browser asks for the paper, choose the same one, in the direction that the page names. In Safari you always have to do that yourself. |

The tools stand between the picture and the palette. On a computer each has its word. On a phone
held upright the palette lies below the picture and scrolls sideways. On a phone held sideways it stands to the
right and scrolls down. In both, the recipe of the colour you choose appears in the message line.

Small regions show their number once you zoom in. Hovering over a region also shows its number, at the
bottom of the window.

## Good to know

- Your paintings are stored in this browser on this device, and nowhere else. Clearing the browser's data deletes
  them, and Safari may delete them after about a week without a visit. If a browser refuses to store anything,
  the page says so, and asks before another picture replaces the painting.
- Of your own kit files, only the last one reopens by itself. Open an earlier one again, and its painting comes
  back too, even if the file has another name.
- Two windows of the same browser with the same picture show the same painting. What you paint in one of them
  clears the undo steps of the other.
- Grey areas can stay grey. Once everything else is painted, the page says so, and the picture can be saved. If you
  want to paint a grey area, tap it with another colour, and the page names its paint.
- On the printed template, regions too small for a readable number have none. The print window says how many
  that are on the paper you choose. Larger paper has room for more numbers.
- Browsers limit the size of a picture. A kit with more than about 268 million pixels, or fewer in
  some browsers, is saved at the largest size that fits.
- You can also download `index.html` and open it from your disk. The catalog does not work there, because
  browsers do not let such a page read other files. **Open kit...** does.

## Kit files

A kit is a JSON file with the regions of a picture, the curves around them and the paints to use. The
page reads versions 2 and 3 of the `paint-kit` format. Kits are made from photos by a separate program
that is not published. The kits of the catalog are in `catalog\kits`.

## Add a picture to the catalog

This needs Windows, and a copy of this repository on your computer.

1. Copy the kit to `catalog\kits`.
2. Add an entry to `catalog\pictures.json`:

   ```json
   { "id": "rye-36", "kit": "rye-36.json", "kind": "painting", "genre": "landscape", "added": "2026-12-26 14:58", "settings": "",
     "name": { "en": "Rye", "ru": "Рожь", "es": "Centeno" },
     "artist": { "en": "Ivan Shishkin", "ru": "Иван Шишкин", "es": "Iván Shishkin" } }
   ```

   | Field | Content |
   |---|---|
   | `id` | Lower-case letters, digits and hyphens. No other entry may have the same. A kit with other regions or paints needs a new one, because paintings are stored under it. |
   | `kit` | The name of the file in `catalog\kits`, with the same upper-case and lower-case letters |
   | `kind` | `painting`, `drawing` or `photograph` |
   | `genre` | `history`, `portrait`, `everyday`, `landscape`, `animals` or `still-life`. See below. |
   | `added` | Day and time of publishing, such as `2026-12-28 18:08`. The page shows the day and sorts by the time, so a picture that is published later needs the later time. |
   | `settings` | Optional: a note on how the kit was made |
   | `name` | The name of the picture. `en` is required, and `ru` and `es` stand beside it. In a language without a name, the page shows the English one. |
   | `artist` | Optional, in the same form |
   | `collection` | Optional, in the same form: the name of the one collection that the picture belongs to. Write it alike in every picture of the collection. |

3. Build the catalog:

   ```powershell
   powershell -ExecutionPolicy Bypass -File build-catalog.ps1
   ```

   The command counts the paints, works out the complexity and draws the small pictures. If something is
   wrong, it says what and changes nothing.
4. Look at the result before you publish it. The page needs a web server for that. With Python installed,
   run `python -m http.server 8000` in this folder and open http://localhost:8000.
5. Commit and push. GitHub publishes the page a minute or so later.

If you replace a picture, a page that is still open keeps offering the old one. As soon as someone clicks it, the
page fetches the new list and says that the picture is no longer in the catalog.

Save `pictures.json` as UTF-8, so that Russian and Spanish letters survive.

The genres are those of the [hierarchy of genres](https://en.wikipedia.org/wiki/Hierarchy_of_genres), and
photographs are sorted into them as well:

| Genre | Pictures |
|---|---|
| `history` | Events from history, religion and myth |
| `portrait` | People who sat for the picture |
| `everyday` | Scenes of everyday life, which the article calls genre painting |
| `landscape` | Landscapes, seascapes and views of towns |
| `animals` | Animals |
| `still-life` | Fruit, flowers and things, also flowers that grow in a field |

The complexity is the total length of the lines between the regions, measured in sides of a square as large
as the picture. A picture below 90 is easy, one from 90 is medium, and one from 140 is hard.

## Texts and languages

Everything the page says stands in the table `TEXTS` in `index.html`, one entry per text with its languages
side by side. To correct a text, change it there. Some page tests quote texts and need the same change.

- The page fills in the words in braces, such as `{count}`. They stay as they are in every language.
- A text that depends on a number has a list of forms: one, few and many in Russian and other languages with
  these three forms, one and other in English and Spanish.

A further language needs four things:

1. An entry in `LANGUAGES`, just above the table. Its code is in lower case and has no region, as in `pt`.
2. A text in every entry of `TEXTS`.
3. The names, artists and collections in `catalog\pictures.json`, followed by a new build of the catalog.
4. The number of its forms in the test "every text has every language" in `tests\page-test.html`. This test
   reports a text that is missing.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File tests\test-build-catalog.ps1
powershell -ExecutionPolicy Bypass -File tests\test-page.ps1
```

The first one tests the command, the second one the page, in Chrome and Edge.
