# Seamless tiles (drawing wraps around the edges) and items.
palette :sweetie16
ramp :grass, "#38b764"
ramp :stone, "#7b8494"
ramp :wood, "#a8643c"

tile :grass, 16 do
  rect 0, 0, 16, 16, :grass
  [[2, 3], [10, 1], [6, 9], [14, 12]].each do |x, y|
    polyline [[x, y], [x + 1, y + 1], [x + 2, y]], :grass_dark
    pixel x + 1, y, :grass_light
  end
end

tile :bricks, 16 do
  rect 0, 0, 16, 16, :stone_dark
  [[0, 0], [8, 0], [4, 8], [12, 8]].each do |x, y|
    rect x, y, 7, 7, :stone
    line x, y, x + 6, y, :stone_light
    line x, y, x, y + 6, :stone_light
  end
  inside(:stone) { noise 0, 0, 16, 16, :stone_dark, amount: 0.08, seed: 4 }
end

tile :water, 16, fps: 4 do
  rect 0, 0, 16, 16, :blue
  frames :flow, 4 do |i, _t|
    line 2 + i * 4, 3, 6 + i * 4, 3, :sky
    line 4 + i * 4, 4, 5 + i * 4, 4, :cyan
    line 10 - i * 4, 11, 14 - i * 4, 11, :sky
  end
end

sprite :chest, 16, 16, origin: [8, 14] do
  rect 2, 3, 12, 11, :wood, radius: 2
  inside do
    rect 2, 7, 12, 1, :black
    rim :bottom, :wood_dark
    rim :top, :wood_light
    mirror { rect 3, 3, 1, 11, :yellow }
  end
  rect 7, 6, 2, 3, :yellow
  outline :black
end

sprite :potion, 16, 16 do
  circle 7.5, 9.5, 4.5, :sky
  rect 6, 2, 4, 4, :white
  rect 6, 1, 4, 2, :orange
  inside(:sky) do
    rect 0, 0, 16, 8, "#c8e4f8"
    dither 0, 8, 16, 2, :cyan
    rim :bottom_right, :blue
  end
  pixel 5, 8, :white
  outline :black
end
