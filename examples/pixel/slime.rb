# An animated slime with two palette-swapped variants, packed into one sheet.
palette ink: "#1a1c2c", white: "#f4f4f4"
ramp :goo, "#38b764"
ramp :lava, "#e4573d"
ramp :ice, "#41a6f6"

# w x h body sitting on the ground line, eyes following the squash.
part :slime do |w, h, mood|
  x = (width - w) / 2
  y = 15 - h
  layer do
    bleed { ellipse x, y, w, h * 1.4, :goo }  # cut off at the ground line below
    rect 0, 15, width, 3, :clear
    rim :bottom, :goo_dark, width: 2
    rim :right, :goo_dark
    ellipse x + 2, y + 1, 4, 2, :goo_light unless mood == :hurt
    outline :ink
  end
  eye = y + h / 2
  mirror do
    if mood == :hurt
      polyline [[6, eye - 2], [7, eye - 1], [6, eye]], :ink   # > <
      pixel 8, eye + 2, :ink
    else
      rect 5, eye, 2, 2, :ink
      pixel 5, eye, :white
    end
  end
end

sprite :green_slime, 18, 18, origin: [9, 16], fps: 6 do
  frames :idle, 4 do |_i, t|
    squash = wave(t)
    slime 12 + squash * 2, 9 - squash, :calm
  end
  frame(:hurt) { slime 14, 7, :hurt }
end

variant :lava_slime, of: :green_slime, recolor: { goo: :lava, goo_dark: :lava_dark, goo_light: :lava_light }
variant :ice_slime, of: :green_slime, recolor: { goo: :ice, goo_dark: :ice_dark, goo_light: :ice_light }

sheet :slimes
