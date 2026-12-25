# An animated high-resolution slime with palette-swapped variants.
palette ink: "#1a1c2c", white: "#ffffff"
ramp :goo, "#38b764"
ramp :lava, "#e4573d"
ramp :ice, "#41a6f6"

# w x h body resting on y = 440, with the face following the squash.
part :slime do |w, h, mood|
  top = 440 - h
  shadow_w = w * 1.05
  ellipse 256 - shadow_w / 2, 418, shadow_w, 44, "#00000040"

  layer do
    blob [[256, top], [256 + w * 0.36, top + h * 0.25], [256 + w * 0.5, top + h * 0.75], [256 + w * 0.38, 438],
          [256, 442], [256 - w * 0.38, 438], [256 - w * 0.5, top + h * 0.75], [256 - w * 0.36, top + h * 0.25]], :goo
    rim :bottom_right, :goo_dark, width: 34, soft: 5
    rim :top_left, :goo_light, width: 12, soft: 3
    inside do
      at(256 - w * 0.2, top + h * 0.24) { rotate(-24, about: [0, 0]) { ellipse(-44, -20, 88, 40, alpha(:white, 0.75)) } }
      circle 256 - w * 0.33, top + h * 0.45, 11, alpha(:white, 0.6)
      circle 256 + w * 0.26, top + h * 0.72, 16, alpha(:goo_light, 0.6)
      circle 256 + w * 0.33, top + h * 0.55, 9, alpha(:goo_light, 0.6)
    end
    outline :ink, width: 12
  end

  eye = top + h * 0.55
  if mood == :hurt
    mirror { polyline [[180, eye - 18], [212, eye], [180, eye + 18]], :ink, width: 12 }
    ellipse 236, eye + 26, 40, 30, :ink
  else
    [196, 316].each do |x|
      ellipse x - 20, eye - 28, 40, 56, :ink
      circle x - 6, eye - 12, 9, :white
    end
    curve [[228, eye + 26], [256, eye + 42], [284, eye + 26]], :ink, width: 9
  end
end

vector :green_slime, 512, 512, origin: [256, 440], fps: 8 do
  frames :idle, 6 do |_i, t|
    slime 330 + wave(t, 26), 270 - wave(t, 26), :calm
  end
  frame(:hurt) { slime 384, 190, :hurt }
end

variant :lava_slime, of: :green_slime, recolor: { goo: :lava, goo_dark: :lava_dark, goo_light: :lava_light }
variant :ice_slime, of: :green_slime, recolor: { goo: :ice, goo_dark: :ice_dark, goo_light: :ice_light }

sheet :slimes, padding: 8
