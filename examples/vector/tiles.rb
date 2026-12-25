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
  blob [[200, 30], [290, 50], [300, 120], [230, 150], [180, 90]], alpha(:grass_light, 0.35)
  blob [[40, 190], [110, 200], [90, 280], [10, 270]], alpha(:grass_dark, 0.25)
  tuft 60, 70
  tuft 4, 160, 1.2
  tuft 150, 252, color: :grass_light
  tuft 190, 130, 0.8
  [[110, 130], [250, 6]].each do |x, y|
    5.times { |i| circle(*polar(x, y, 9, i * 72), 6, :petal) }
    circle x, y, 5, "#f2b632"
  end
end

vector :cobbles, 256, 256, tile: true, meta: { walkable: true, footstep: "stone" } do
  rect 0, 0, 256, 256, darken(:stone_dark, 0.35)
  4.times do |row|
    3.times do |col|
      x = col * 85.33 + row.odd?.then { _1 ? 42 : 0 }
      y = row * 64
      layer do
        rect x + rand(3), y + rand(3), 76 + rand(5), 54 + rand(5), %i[stone stone_light stone].sample(random: Random.new(row * 3 + col)), radius: 20
        rim :bottom, :stone_dark, width: 9, soft: 2
        rim :top, alpha("#ffffff", 0.35), width: 5
      end
    end
  end
end
