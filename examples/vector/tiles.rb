# Seamless vector tiles: anything hanging over an edge comes back on the other side.
px_per_unit 128
palette ink: "#1f2a1c", petal: "#fff4d6"
ramp :grass, "#5fae48"
ramp :stone, "#8d95a3"

part :tuft do |x, y, size = 1, color: :grass_dark|
  [-22, 0, 22].each do |lean|
    curve [[x, y], [x + lean * 0.3 * size, y - 16 * size], [x + lean * size, y - 30 * size]], color, width: 6 * size
  end
end

vector :grass, 256, 256, tile: true, meta: { walkable: true, footstep: "grass" } do
  rect 0, 0, 256, 256, :grass
  # Keep big shapes faint: strong ones give the repeat away.
  14.times { |i| ellipse rand(256), rand(256), 50 + rand(50), 24 + rand(24), alpha(i.even? ? :grass_light : :grass_dark, 0.12) }
  tuft 60, 70
  tuft 4, 160, 1.2
  tuft 150, 252, color: :grass_light
  tuft 190, 130, 0.8
  [[110, 130], [250, 6]].each do |x, y|
    5.times { |i| circle(*polar(x, y, 9, i * 72), 6, :petal) }
    circle x, y, 5, "#f2b632"
  end
end

# A lumpy stone about w x h, centered on x, y.
part :cobble do |x, y, w, h, color|
  layer do
    blob 8.times.map { |i| [x + polar(0, 0, w / 2 + rand(5), i * 45)[0], y + polar(0, 0, h / 2 + rand(5), i * 45)[1]] }, color
    rim :bottom, :stone_dark, width: 9, soft: 2
    rim :top, alpha("#ffffff", 0.3), width: 5, soft: 1
  end
end

vector :cobbles, 256, 256, tile: true, meta: { walkable: true, footstep: "stone" } do
  rect 0, 0, 256, 256, darken(:stone_dark, 0.35)
  rows = [[70, 52, 74, 60], [56, 78, 54, 68], [76, 58, 66, 56], [54, 70, 60, 72]]   # stone widths; each row adds up to 256
  rows.each_with_index do |widths, row|
    x = row.odd? ? 30 : 0
    widths.each do |w|
      cobble x + w / 2, row * 64 + 30 + rand(5), w - 10, 52, mix(:stone, :stone_light, rand(5) * 0.1)
      x += w
    end
  end
end

# Barn boards: grain gives each plank its own texture, and multiply keeps it visible under the shading.
vector :planks, 256, 256, tile: true do
  4.times do |i|
    board = mix("#a4683c", "#8a5230", [0.2, 0.9, 0, 0.6][i])
    layer do
      rect 0, i * 64, 256, 64, board
      grain darken(board, 0.45), size: [80, 3], amount: 0.42, contrast: 5, seed: i
      grain lighten(board, 0.25), size: [110, 2], amount: 0.35, contrast: 4, seed: i + 10
    end
    layer(blend: :multiply) { rect 0, i * 64, 256, 64, linear("#ffffff", "#ffffff", "#b89a80", dir: :down) }
    rect 0, i * 64 + 61, 256, 3, "#2c170c"
    joint = [40, 168, 96, 220][i]
    rect joint, i * 64, 3, 62, "#2c170c"
    [joint - 9, joint + 12].product([14, 46]).each { |x, y| circle x, i * 64 + y, 2.5, "#3a2317" }
  end
end
