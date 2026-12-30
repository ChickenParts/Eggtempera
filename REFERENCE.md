# Eggtempera reference

A Ruby DSL for game art, in two flavors that share palettes, parts, animation and sheets:

- **`vector`**: high-resolution art. Exports SVG, and PNG at any density. **Use this unless you want pixel art.**
- **`sprite` / `tile`**: pixel art on a small grid. Exports PNG.

Write a script, render it, **look at the preview PNG**, fix, repeat.

```ruby
palette ink: "#1a1c2c", white: "#fff"    # named colors
ramp :goo, "#38b764"                     # defines :goo_dark :goo :goo_light

vector :blob_guy, 512, 512 do
  layer do
    blob [[256, 120], [400, 220], [420, 400], [256, 430], [92, 400], [112, 220]], :goo
    rim :bottom_right, :goo_dark, width: 30, soft: 5     # shading
    inside { ellipse 160, 180, 80, 40, alpha(:white, 0.7) }   # highlight, cut to the body
    outline :ink, width: 12
  end
  mirror { ellipse 176, 260, 40, 56, :ink }              # both eyes
end
```

```
tempera render guy.rb -o out --density 1,2   # SVG, PNG, JSON, and a @2x PNG + JSON
tempera show guy.rb blob_guy                 # print the SVG (pixel sprites print as pasteable `art`)
```

Pass `-` as the file to read stdin. `--json` prints a summary for machines. Exit code is 1 on errors, and with
`--strict` also on warnings. `--scale N` sets the preview zoom. Previews have rulers; tiles also get a 3x3 repeat view.
PNGs of vectors, and font files, need `rsvg-convert`; without it you get SVG only.

## Rules

- (0, 0) is top-left, y goes down. The background is transparent. Later drawing goes on top.
- Drawing past the edge of the canvas is cut off and reported as a warning.
- Colors: a palette symbol, `"#rgb"`, `"#rrggbb"` or `"#rrggbbaa"`. Color `nil` with `outline:` draws only the border.
- The same script always gives the same picture; `rand` is seeded per drawing. (Avoid `shuffle`, `sample`, `Time`.)
- It is plain Ruby: loops, locals and math all work. Share drawing code with `part`, not `def`.
  A part works in both flavors if the verbs it uses do.

## Top level

| Verb | Notes |
|---|---|
| `palette :builtin   or   palette name: "#rrggbb", ...` | Builtins below. Repeated calls merge. |
| `ramp :name, "#rrggbb"` | Hue-shifted `:name_dark`, `:name`, `:name_light`. |
| `px_per_unit number` | World scale for the whole script, e.g. pixels per meter. Written to the metadata; drawing is unaffected. |
| `use "file.rb"` | Runs another script first, looked up next to this one: share palettes, parts and constants between scripts. Each file runs once. |
| `font :name, "file.ttf"` | Loads a `.ttf` or `.otf`, looked up next to the script, for vector `text`. |
| `sprite(name, width, height, origin: [w/2, h/2], fps: 8, px_per_unit: nil, meta: {}) { ... }` | Pixel art. `origin` is exported as the pivot. `px_per_unit:` overrides the script's. `meta:` is your own data: numbers, strings, true/false. |
| `vector(name, width, height, origin: [w/2, h/2], fps: 8, tile: false, px_per_unit: nil, meta: {}) { ... }` | High-resolution drawing, exported as SVG and PNG. `tile: true` makes it seamless: shapes, passes and shadows wrap around the edges, and the pivot is (0, 0) unless given. |
| `tile(name, size, fps: 8, px_per_unit: nil, meta: {}) { ... }` | Pixel art. All drawing, `outline` and `rim` included, wraps around the edges, so it is seamless. Pivot is (0, 0). |
| `variant name, of: sprite, recolor: { from => to }, meta: {}` | Palette swap of every frame, including gradients and shades made from a swapped color with `alpha`, `darken`, `lighten` or `mix`. `ramp` shades are separate colors: map each one. |
| `part(name) { \|args\| ... }` | Reusable drawing. Call it like a verb: `eye 3, 4`. Arguments can have defaults: `{ \|x, y, r = 5, color: :ink\| ... }`. |
| `sheet name, [sprite, ...], padding: 1` | Packs sprites into one PNG + JSON. No list = all so far. Packed in order; one sprite's frames share a row. Pixel and vector drawings need separate sheets. |
| `font_sheet(name, font, size: 32, color: "#fff", chars: " ".."~", margin: 0, padding: 1, kerning: true) { passes }` | A font as an image for the game to set text with; positions and spacing go in the JSON5. See "Font sheets". |

Builtin palettes:

- `:sweetie16`: black purple red orange yellow lime green teal navy blue sky cyan white silver slate charcoal
- `:pico8`: black navy plum forest brown slate silver white red orange yellow green blue lavender pink peach
- `:gameboy`: darkest dark light lightest

## Animation

| Verb | Notes |
|---|---|
| `frames(tag, count, fps: nil, play: :forward) { \|i, t\| ... }` | `i` is 0, 1, 2...; `t` is `i / count`, so loops close cleanly. `play:` tells the game how to run them: `:forward`, `:reverse`, or `:pingpong` for there and back (4 frames play 0 1 2 3 2 1), so draw only the poses going there. |
| `frame(tag, fps: nil) { ... }` | A single tagged frame. |

Anything drawn before a `frames` block is the starting picture of its frames. Drawing after the last one has no
effect and is reported, so put passes like `outline` inside the block.

## Vector drawing

Coordinates can be fractions. Angles are degrees, clockwise, and 0 points up for `arc` and `polar`.

| Shape | Notes |
|---|---|
| `rect x, y, w, h, color, radius: 0, outline: nil, width: 2` | On every shape, `outline:` is a border centered on the edge, `width:` thick. |
| `ellipse x, y, w, h, color, outline: nil, width: 2` | Bounding box, like `rect`. |
| `circle cx, cy, r, color, outline: nil, width: 2` | |
| `polygon [[x, y], ...], color, radius: 0, outline: nil, width: 2` | `radius:` rounds the corners. |
| `blob [[x, y], ...], color, outline: nil, width: 2` | Smooth closed shape **through** the points. Best verb for organic forms. |
| `star cx, cy, r, color, points: 5, inner: 0.5, radius: 0, outline: nil, width: 2` | `inner` is the inner radius as a fraction of `r`. |
| `path "M0 0 C...", color, outline: nil, width: 2` | SVG path data. |
| `line x1, y1, x2, y2, color, width: 2` | Strokes have round ends. |
| `polyline [[x, y], ...], color, width: 2` | |
| `curve [[x, y], ...], color, width: 2` | Smooth stroke through the points. |
| `arc cx, cy, r, from, to, color, width: 2` | |
| `text x, y, string, color, size: 32, font: "sans-serif", align: :left, bold: false` | `y` is the first baseline; `"\n"` starts a new line. **Use `font: :name`** from a loaded `font`: letters become shapes, so they look the same everywhere, are checked for overflow, and a missing character is an error. A string like `"sans-serif"` uses installed fonts: it can differ between machines and is not checked. `bold:` is for those only. |

A color can also be a gradient: `linear(:a, :b, ..., dir: :down)` (`:up :left :right` or degrees, 0 = right) or
`radial(:center, :edge, at: [0.5, 0.5], r: 0.5)`, both relative to the shape's own box.

| Pass | Notes |
|---|---|
| `outline color, width: 4` | Around the outside of everything in the layer, and behind it. Leave a margin for it. Shows through translucent shapes; use the shape's own `outline:` there. |
| `shadow color, dx: 0, dy: 8, blur: 8, spread: 0` | Behind the layer. For a glow: `dx: 0, dy: 0` with some `spread:`. |
| `rim side, color, width: 8, soft: 0` | Shades the edge of the layer's filled shapes facing `:top :bottom :left :right :top_left :top_right :bottom_left :bottom_right`. Shapes merge into one silhouette; to shade one, give it its own `layer`. `soft:` blurs the inner side. Strokes (`line`, `curve`...) are not shaded. |
| `grain color, size: 8, amount: 0.5, contrast: 4, seed: 0` | Texture on the layer's filled shapes: specks of `color`, about `size:` px, covering about `amount:` of them. `size: [90, 3]` stretches them, for wood grain, straw, grass, fur or brushed metal. `contrast:` 1 is misty, 10 is crisp. Stack a few with different colors, sizes and seeds. Seamless on tiles. |

| Block | Notes |
|---|---|
| `inside(*colors) { ... }` | Draw only within filled shapes already in the layer, or only those of the given colors. |
| `layer(opacity: 1.0, blur: 0, blend: :normal) { ... }` | Groups drawing. Scopes `outline`, `shadow`, `rim`, `grain` and `inside`. `blend:` is how it mixes with what is below: `:multiply` darkens (shade over texture), `:screen` lightens (glows), `:overlay` and `:soft_light` add contrast. |
| `at(dx, dy) { ... }` | Offset. |
| `rotate(degrees, about: [w/2, h/2]) { ... }` | |
| `scale(sx, sy = sx, about: [w/2, h/2]) { ... }` | |
| `mirror(axis = :x, about: nil) { ... }` | Draws the block and its reflection: `:x` left-right, `:y`, `:both`. |
| `bleed { ... }` | Off-canvas drawing is intended; no warnings. |
| `stamp name, x, y, frame: 0, scale: 1, rotate: 0, flip: nil, recolor: {}` | Draw an earlier vector with its top-left at x, y. |

- Passes cover what the layer holds **so far**, so call them after the shapes.
- `about:` defaults to the center of the canvas, even inside `at`.
- Light turns with the art: a `layer` inside `mirror` or `rotate` has its `rim`, `shadow` and `grain` flipped or turned too. To keep
  the light fixed, put the `layer` outside and transform only the shapes within it.

Also: `polar(cx, cy, r, degrees)` gives an `[x, y]`, handy for spikes, petals and gears.
`text_width(string, size: 32, font: :name)` is the width of text in a loaded font, spaces included, for buttons and labels that fit.

**Recipe:** build each part (body, hat, sword) in its own `layer`: base shape, `rim` dark, `rim` light, details with
`inside`. Wrap them in one outer `layer` ending in `outline`, then `shadow`. Faces and glints go on last.

## Pixel drawing

Numbers are rounded to whole pixels. `:clear` erases. `outline:` on a shape is a border just inside its edge.

### Shapes

| Verb | Notes |
|---|---|
| `pixel x, y, color` | |
| `line x1, y1, x2, y2, color, width: 1` | Both ends included. |
| `polyline [[x, y], ...], color, width: 1` | |
| `rect x, y, w, h, color, outline: nil, radius: 0` | |
| `ellipse x, y, w, h, color, outline: nil` | Bounding box, like `rect`. |
| `circle cx, cy, r, color, outline: nil` | `2r + 1` px wide. Use halves for even widths: `circle 7.5, 7.5, 3.5` is 8 wide. |
| `polygon [[x, y], ...], color, outline: nil` | |
| `art x, y, text, "#" => color, ...` | One character per pixel. `.` and space are transparent. |
| `text x, y, string, color, scale: 1, font: :small` | `x, y` is the top left. `:small` is 3x5, uppercase only, 4 px per character, 6 px per line. `:big` is up to 5x7 with lowercase and all of ASCII, plus 2 px for tails, 10 px per line; widths vary. |

```ruby
art 0, 0, <<~ART, "o" => :red, "#" => :ink   # start rows with "." not spaces: <<~ strips indents
  .oo#oo.
  ooooooo
  .ooooo.
  ...o...
ART
```

### Texture

| Verb | Notes |
|---|---|
| `dither x, y, w, h, color, amount: 0.5` | Ordered dots; 0.5 is a checkerboard. |
| `gradient x, y, w, h, [color, ...], dir: :down, dither: true` | `:down :up :left :right`. Uses only the colors given. |
| `noise x, y, w, h, color, amount: 0.1, seed: 0` | Random specks. |

### Passes over the current layer

These look at what is already drawn. They ignore `at` and `mirror`, except `flood`'s start point.

| Verb | Notes |
|---|---|
| `outline color, corners: false` | 1 px around everything drawn. Leave a 1 px margin for it. |
| `rim side, color, width: 1` | Shades the edge of **everything in the layer** facing one side: `:top :bottom :left :right :top_left :top_right :bottom_left :bottom_right`. A diagonal covers both of its sides. To shade one shape, give it its own `layer`. |
| `flood x, y, color` | 4-way fill. |
| `recolor from => to, ...` | |

### Blocks

| Verb | Notes |
|---|---|
| `at(dx, dy) { ... }` | Offset. Nests. |
| `mirror(axis = :x, about: nil) { ... }` | `:x` left-right, `:y` top-bottom, `:both`. Default is the canvas center; `about: 8` is the line between pixels 7 and 8 (`[x, y]` for `:both`). |
| `layer(opacity: 1.0) { ... }` | Draw separately, then composite. Scopes `outline`, `rim`, `flood`, `recolor`. |
| `inside(*colors) { ... }` | Draw only over existing pixels, or only over the given colors. Good for shading. |
| `bleed { ... }` | Off-canvas drawing is intended; no warnings. |
| `stamp name, x, y, frame: 0, flip: nil, rotate: 0, recolor: {}` | Draw an earlier sprite. `flip: :x :y :both`, `rotate:` 90/180/270 clockwise. |

**Recipe:**

1. Silhouette first, with 2 or 3 flat colors, inside a 1 px margin.
2. Each shape in its own `layer`: `rim :top_left` with the light color, then `rim :bottom_right` with the dark one.
   For texture that stays in the shape: `inside(:base) { dither ... }` or `noise`.
3. `outline` last, in the same `layer` as the thing it outlines.
4. Look at the preview, then at 1x: if it does not read small, simplify.

## Font sheets

```
font :title, "title.ttf"
font_sheet :score, :title, size: 48, chars: "0123456789:+", margin: 8 do
  inside { rect 0, 0, width, height, linear(:gold, :red) }
  outline :ink, width: 5
end
font_sheet(:tiny, :big, margin: 1) { outline :ink }     # the pixel fonts work too: :small or :big
```

- The optional block runs on every letter after it is drawn, and gets the character: `{ |char| ... }`. All cells are equally tall, so a
  gradient over `height` lines up. Give outlines, shadows and glows a `margin:`, or they are cut off.
- Draw letters in white (the default) to tint them in the game.
- `chars:` is a string or range. Without it you get what the font has of ASCII. `size:` is for loaded fonts only.
- Kerning is measured for every pair of characters, so it gets slow past a few hundred. `kerning: false` skips it.

## Values

Everywhere: `width`, `height`, `rand`, `wave(t, amount = 1, phase: 0)` (a smooth loop: 0, amount, 0, -amount; whole pixels in
pixel drawings), and colors: `lighten(color, 0.2)`, `darken(color, 0.2)`, `mix(a, b, 0.5)`, `alpha(color, 0.5)`.
`text_width(string)` works in both. Vector drawings need `font:` too; pixel drawings take `scale:` and `font: :big`.

## Output

- `out/NAME.svg` (vector only), `out/NAME.png`: a sprite's frames left to right with no gaps, or a packed sheet. A strip
  over 8192 px wide wraps to more rows, so read positions from the JSON.
- `out/NAME.json`: Aseprite-style atlas. `frames[]` has `filename` (`coin_0`), `frame` {x, y, w, h} and `duration` in ms;
  `meta.frameTags` has the tags (`spin`, or `coin_spin` in a sheet of several sprites); `direction` is its `play:`. `meta.slices` has the pivots.
  The PNG is the safe choice for engines. The SVG uses clip paths, masks and blur filters (from `inside`, `rim`,
  `shadow`, `soft:`, `grain`), which browsers handle but simpler SVG importers may not. For tiles with blurs always use the PNG:
  some renderers fade blurs at the edge of an SVG, which shows as a seam.
- `out/NAME@2x.png` and `.json`: with `--density 1,2`, vectors only. The JSON is scaled to match.
- `out/SCRIPT.json5`: one file for the whole render, named after the script, made for game loaders. In 1x pixels:

  ```json5
  { sprites: { boxcar: {
    images: { "1": "boxcar.png", "2": "boxcar@2x.png" },     // by density: multiply the numbers below by it
    w: 340, h: 176, origin_x: 170, origin_y: 160,             // w and h are of one frame
    px_per_unit: 20,                                          // if declared
    tile: true,                                               // tiles only
    frames: [{ x: 0, y: 0, ms: 125 }], tags: { roll: { first: 0, last: 3 } },   // only with 2 or more frames
                                              // a tag also has play: "reverse" or "pingpong" if that was asked for
    meta: { axles: 4 },                                       // if declared
  } } }
  ```
  With a `font_sheet` there is also `fonts`. Positions are from the pen, which sits on the baseline:

  ```json5
  { fonts: { score: {
    images: { "1": "score.png" },
    size: 48, line_height: 57.6,              // from one baseline to the next
    ascent: 34, descent: 1,                   // how far the letters reach above and below the baseline, without margin
    chars: { A: { x: 0, y: 0, w: 46, h: 51, dx: -8, dy: -42, advance: 27.4 } },   // a space has w: 0 and only moves the pen
    kerning: { A: { V: -4.1 } },              // extra space between A and a V after it; left out if there is none
  } } }
  ```

  For each character: `pen_x += kerning[previous][char] or 0`, draw its cell at `pen_x + dx, pen_y + dy`, `pen_x += advance`.
- `out/preview/NAME.png`: for looking at only. Not a game asset.
