# A 28x24 hen that walks and pecks, in three breeds.
palette ink: "#2a1a2e", white: "#ffffff", comb: "#e03a3e", beak: "#f2a02c", leg: "#d9822b"
ramp :feather, "#f3e3c8"
ramp :rust, "#c4622d"
ramp :coal, "#4a4a68"

# Feet stand on row 21. `lift` raises a foot off the ground.
part :leg do |hip, foot, lift|
  line hip, 17, foot, 20 - lift, :leg
  line foot, 21 - lift, foot + 1, 21 - lift, :leg
end

# Both heads are 5x5 with their top left at x, y.
part :head_up do |x, y|
  rect x, y, 5, 5, :feather, radius: 1
  rect x + 5, y + 2, 2, 1, :beak
  pixel x + 5, y + 3, :comb
  art x + 1, y - 2, "#.#\n###", "#" => :comb
  pixel x + 3, y + 1, :ink
end

# The same head turned to point its beak at the ground.
part :head_down do |x, y|
  rect x, y, 5, 5, :feather, radius: 1
  rect x + 2, y + 5, 1, 2, :beak
  pixel x + 1, y + 5, :comb
  art x + 5, y + 1, "##\n#.\n##", "#" => :comb
  pixel x + 3, y + 2, :ink
end

part :hen do |x, y, tail: 0, down: false|
  layer do
    layer do
      ellipse 4, 9, 13, 9, :feather
      polygon [[2, 5 + tail], [4, 5 + tail], [8, 10], [6, 14], [3, 11]], :feather              # tail
      if down
        polygon [[9, 9], [16, 9], [x + 2, y - 3], [x + 4, y + 1], [x, y + 1], [14, 14]], :feather   # neck arches over
      else
        polygon [[x, y + 3], [x + 4, y + 3], [16, 13], [11, 14], [10, 10]], :feather
      end
      rim :bottom, :feather_dark, width: 2
      rim :top_left, :feather_light
      polyline [[7, 12], [8, 14], [11, 14], [12, 13]], :feather_dark                           # wing
    end
    down ? head_down(x, y) : head_up(x, y)
    outline :ink
  end
end

sprite :hen, 28, 24, origin: [10, 22], fps: 8 do
  frames :walk, 4 do |i, _t|
    near, far = [[[2, 0], [-2, 0]], [[0, 0], [0, 2]], [[-2, 0], [2, 0]], [[0, 2], [0, 0]]][i]
    leg 11, 11 + far[0], far[1]
    leg 9, 9 + near[0], near[1]
    at(0, i.odd? ? -1 : 0) { hen i.odd? ? 13 : 14, i.odd? ? 5 : 4, tail: i.odd? ? 1 : 0 }
  end
  frames :peck, 4, fps: 8, play: :pingpong do |i, _t|   # there and back: up, reach, peck, lift, peck, reach
    leg 11, 12, 0
    leg 9, 9, 0
    case i
    when 0 then hen 14, 4
    when 1 then hen 17, 8, tail: -1
    when 2 then hen 19, 15, tail: -2, down: true    # beak on the ground
    when 3 then hen 19, 13, tail: -2, down: true    # lifts off, then pecks again on the way back
    end
  end
end

variant :rusty_hen, of: :hen, recolor: { feather: :rust, feather_dark: :rust_dark, feather_light: :rust_light }
variant :midnight_hen, of: :hen, recolor: { feather: :coal, feather_dark: :coal_dark, feather_light: :coal_light }

sheet :hens
