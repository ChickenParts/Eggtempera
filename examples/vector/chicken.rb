# A hen that walks and pecks, in three breeds. Moving pieces are parts that take a pose.
palette ink: "#2a1a2e", white: "#ffffff"
ramp :feather, "#f3e3c8"
ramp :rust, "#c4622d"
ramp :coal, "#4a4a68"
ramp :comb, "#e03a3e"
ramp :leg, "#f2a02c"

# Hip to foot. Chicken "knees" are ankles, so they bend backward.
part :leg do |hip_x, foot_x, lift, color|
  foot_y = 444 - lift
  ankle = [(hip_x + foot_x) / 2 - 16 - lift * 0.5, 398 - lift * 0.6]
  layer do
    polyline [[hip_x, 350], ankle, [foot_x, foot_y]], color, width: 13
    rotate(lift * 0.9, about: [foot_x, foot_y]) do
      line foot_x - 18, foot_y, foot_x + 32, foot_y, color, width: 11
      line foot_x, foot_y - 2, foot_x + 24, foot_y - 12, color, width: 10
    end
    outline :ink, width: 8
  end
end

# Drawn around (0, 0), looking right.
part :face do |blink|
  layer do
    polygon [[30, -14], [84, 8], [30, 24]], :leg, radius: 5
    inside { polygon [[24, 7], [90, 7], [30, 34]], :leg_dark }
    outline :ink, width: 8
  end
  if blink
    curve [[-6, -12], [4, -5], [14, -12]], :ink, width: 6
  else
    ellipse 5, -20, 18, 25, :ink
    circle 17, -13, 4, :white
  end
end

part :hen do |head_x, head_y, tilt: 0, tail: 0, wing: 0, blink: false|
  # tail
  layer do
    rotate(tail, about: [150, 270]) do
      [-62, -36, -10].each do |angle|
        rotate(angle, about: [150, 280]) { blob [[128, 280], [116, 190], [142, 142], [172, 190], [172, 280]], :feather }
      end
    end
    rim :bottom_left, :feather_dark, width: 14, soft: 4
    outline :ink, width: 10
  end
  # comb and wattle, tucked behind the head
  layer do
    at(head_x, head_y) do
      rotate(tilt, about: [0, 0]) do
        circle(-26, -40, 17, :comb)
        circle 0, -52, 21, :comb
        circle 26, -40, 16, :comb
        ellipse 18, 18, 30, 50, :comb
      end
    end
    rim :bottom_right, :comb_dark, width: 8, soft: 2
    outline :ink, width: 10
  end
  # body, neck and head are one silhouette; the neck narrows along a bend from chest to head
  layer do
    blob [[118, 250], [180, 236], [262, 212], [336, 236], [354, 296], [318, 358], [238, 380], [160, 354], [118, 304]], :feather
    from, to = [276, 300], [head_x, head_y]
    bend = [300 + (head_x - 300) * 0.65, 190 + (head_y - 190) * 0.35]
    sides = 6.times.map do |i|
      s = i / 5.0
      x, y = [0, 1].map { |k| (1 - s)**2 * from[k] + 2 * s * (1 - s) * bend[k] + s * s * to[k] }
      dx, dy = [0, 1].map { |k| (1 - s) * (bend[k] - from[k]) + s * (to[k] - bend[k]) }
      heading = Math.atan2(dx, -dy) * 180 / Math::PI
      [-90, 90].map { |side| polar(x, y, 64 - 28 * s, heading + side) }
    end
    blob sides.map(&:first) + sides.map(&:last).reverse, :feather
    circle head_x, head_y, 42, :feather
    rim :bottom, :feather_dark, width: 26, soft: 8
    rim :top_left, :feather_light, width: 10, soft: 3
    outline :ink, width: 10
  end
  # wing
  layer do
    rotate(wing, about: [270, 272]) do
      blob [[286, 262], [270, 316], [222, 334], [160, 312], [142, 280], [196, 264], [244, 246]], :feather
      rim :bottom, :feather_dark, width: 14, soft: 4
      rim :top, :feather_light, width: 7, soft: 2
      curve [[176, 294], [196, 306], [216, 302]], :feather_dark, width: 7
      curve [[214, 290], [232, 300], [250, 292]], :feather_dark, width: 7
    end
    outline :ink, width: 8
  end
  at(head_x, head_y) { rotate(tilt, about: [0, 0]) { face blink } }
end

part :ground_shadow do
  ellipse 124, 428, 256, 38, "#00000040"
end

vector :hen, 512, 512, origin: [250, 446], fps: 12 do
  frames :walk, 8 do |i, t|
    # On the ground a foot slides back; in the air it swings forward.
    step = ->(phase) do
      s = (t + phase) % 1
      s < 0.5 ? [40 - 160 * s, 0] : [-40 + 160 * (s - 0.5), 34 * Math.sin((s - 0.5) * 2 * Math::PI)]
    end
    near, far = step[0], step[0.5]
    # The head holds still while the body walks past it, then snaps forward: twice per stride.
    s = t * 2 % 1
    head = s < 0.7 ? 14 - 40 * s : -14 + 93 * (s - 0.7)
    bob = -5 * Math.cos(t * 4 * Math::PI)

    ground_shadow
    leg 262, 262 + far[0], far[1], :leg_dark
    leg 228, 228 + near[0], near[1], :leg
    at(0, bob) { hen 350 + head, 148 - bob, tail: wave(t, 4), wing: wave(t * 2, 3), blink: i == 6 }
  end

  frames :peck, 4, fps: 8, play: :pingpong do |i, _t|   # there and back, so it pecks twice
    down = [0, 0.5, 1, 0.7][i]
    ground_shadow
    leg 262, 276, 0, :leg_dark
    leg 228, 232, 0, :leg
    rotate(13 * down, about: [245, 350]) do
      hen 350 + 52 * down, 148 + 180 * down, tilt: 40 * down, tail: 10 * down, wing: -4 * down
    end
  end
end

variant :rusty_hen, of: :hen, recolor: { feather: :rust, feather_dark: :rust_dark, feather_light: :rust_light }
variant :midnight_hen, of: :hen, recolor: { feather: :coal, feather_dark: :coal_dark, feather_light: :coal_light }

sheet :hens, padding: 8
