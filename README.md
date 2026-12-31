# Eggtempera

A Ruby DSL that lets agents draw game assets: high-resolution vector art (SVG, and PNG at any density) and pixel art.
Both get animations, palette swaps and sprite sheets. No gem dependencies; PNGs of vectors, and text in your own fonts,
need `rsvg-convert` (`librsvg2-bin` on Debian and Ubuntu).

```
gem install eggtempera
tempera docs                                 # the full DSL reference, REFERENCE.md
tempera render guy.rb -o out --density 1,2   # draw a script and preview it
```

Needs Ruby 3.2 or newer. Source, issues and [example scripts](https://github.com/ChickenParts/Eggtempera/tree/metachicken/examples)
are on GitHub: <https://github.com/ChickenParts/Eggtempera>.

What makes it suit agents:

- **They can see their work.** Each sprite gets an enlarged preview with rulers, and `tempera show` prints it as SVG or text.
- **Mistakes explain themselves.** Errors give the line, the usage and the closest valid name. Clipped drawing is reported.
- **Scripts can share.** `use "common.rb"` brings in palettes and parts from another file.
- **Output is repeatable.** The same script gives the same pixels.
- **Output is game-shaped.** SVG and PNG strips or packed sheets, with Aseprite-style JSON holding frames, durations, tags and pivots,
  plus one JSON5 file per render with sizes, origins, world scale and your own values.
- **It does text.** Your own fonts as vector shapes, two built-in pixel fonts, and font sheets with kerning for games to set text with.

Scripts are ordinary Ruby and are **not sandboxed**. Run untrusted ones in a container.

To set an agent up, tell it: "Run `tempera docs`, write a script, render it, and look at the preview before finishing."

## Development

```
bundle install
bundle exec rake                                    # tests
exe/tempera render examples/vector/items.rb -o out  # run from a checkout
```

## License

University of Illinois/NCSA Open Source License. See [LICENSE](LICENSE).
