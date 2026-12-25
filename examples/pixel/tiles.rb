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
    [[1, 2, 1], [9, 6, -1], [4, 10, 1], [12, 14, -1]].each do |x, y, dir|   # rows of crests, sliding opposite ways
      at(x + i * 4 * dir, y) do
        polyline [[0, 1], [1, 0], [4, 0], [5, 1]], :sky
        line 2, 0, 3, 0, :cyan
        line 1, 1, 4, 1, mix(:blue, :navy, 0.4)
      end
    end
  end
end

sprite :chest, 16, 16, origin: [8, 14] do
  layer do                                 # lid
    rect 1, 3, 14, 5, :wood, radius: 2
    rim :top, :wood_light
  end
  layer do                                 # box
    rect 1, 8, 14, 6, :wood
    rim :bottom, :wood_dark
    line 1, 8, 14, 8, :wood_dark           # shade under the lid
  end
  inside { mirror { rect 3, 3, 1, 11, :yellow } }
  rect 7, 7, 2, 3, :yellow
  pixel 7, 9, :orange
  pixel 8, 9, :orange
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
