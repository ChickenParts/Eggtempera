# A treasure chest, an idling wizard and a gem with a ruby variant. Drawn by an agent that had only read `tempera docs`.
palette ink: "#241a33", white: "#ffffff", void: "#2a1626", skin: "#f3bd8f", blush: "#e5806e", beard: "#f1eef8", beard_sh: "#b9b3d6"
ramp :wood, "#a9623a"
ramp :gold, "#f5b52e"
ramp :iron, "#6d7a96"
ramp :robe, "#5a48c4"
ramp :gem, "#2fb4e8"
ramp :ruby, "#e23a5f"
palette gem_deep: darken(:gem_dark, 0.2), ruby_deep: darken(:ruby_dark, 0.2), gem_pale: lighten(:gem_light, 0.35), ruby_pale: lighten(:ruby_light, 0.35)

part(:coin) do |x, y, tilt|
  at(x, y) do
    rotate(tilt, about: [0, 0]) do
      layer do
        ellipse(-27, -17, 54, 34, :gold)
        rim :bottom, :gold_dark, width: 8
        ellipse(-17, -10, 34, 16, nil, outline: :gold_dark, width: 3)
        outline :ink, width: 4
      end
    end
  end
end

part(:rivet) do |x, y|
  circle x, y + 2, 7, :gold_dark
  circle x, y, 6, :gold_light
end

vector :chest, 512, 512 do
  layer do
    # open lid
    layer do
      path "M92 262 L92 176 Q96 84 196 84 L316 84 Q416 84 420 176 L420 262 Z", :wood
      inside do
        [118, 152].each { |y| line 80, y, 432, y, :wood_dark, width: 5 }
        rect 80, 84, 352, 14, alpha(:wood_light, 0.8)
      end
      path "M112 262 L112 184 Q116 104 200 104 L312 104 Q396 104 400 184 L400 262 Z", linear(:void, darken(:wood_dark, 0.25))
      rim :right, :wood_dark, width: 12, soft: 4
    end
    layer do
      path "M92 262 L92 176 Q96 84 196 84 L316 84 Q416 84 420 176 L420 262 L390 262 L390 184 Q386 114 312 114 L200 114 Q126 114 122 184 L122 262 Z", :gold
      rim :bottom_right, :gold_dark, width: 9
      rim :top_left, :gold_light, width: 7
      outline :ink, width: 5
    end
    # treasure
    layer do
      blob [[112, 290], [130, 236], [190, 206], [256, 186], [326, 204], [384, 238], [400, 290]], :gold_dark
      outline :ink, width: 5
    end
    coin 150, 244, -14
    coin 362, 246, 16
    coin 206, 216, -22
    coin 308, 212, 20
    coin 256, 200, 4
    coin 186, 246, 12
    coin 326, 250, -8
    coin 276, 236, -10
    coin 232, 250, 8
    layer do
      polygon [[222, 208], [240, 184], [276, 184], [294, 208], [258, 250]], :ruby, radius: 3
      inside do
        polygon [[222, 208], [244, 208], [258, 250]], :ruby_dark
        polygon [[272, 208], [294, 208], [258, 250]], :ruby_dark
        polygon [[240, 184], [276, 184], [272, 208], [244, 208]], :ruby_light
      end
      outline :ink, width: 5
    end
    # box
    layer do
      rect 80, 262, 352, 172, :wood, radius: 14
      inside do
        [304, 348, 392].each do |y|
          line 70, y, 442, y, :wood_dark, width: 6
          line 70, y + 5, 442, y + 5, alpha(:wood_light, 0.5), width: 3
        end
        [[150, 326, 60], [320, 284, 50], [130, 372, 40], [310, 414, 60], [180, 412, 30], [350, 370, 30]].each do |x, y, l|
          line x, y, x + l, y, :wood_dark, width: 4
        end
        rect 80, 262, 352, 44, linear(alpha(:void, 0.55), alpha(:void, 0))
      end
      rim :bottom_right, darken(:wood_dark, 0.15), width: 16, soft: 5
      outline :ink, width: 5
    end
    # gold bands
    [72, 394].each do |bx|
      layer do
        rect bx, 254, 46, 188, :gold, radius: 10
        rim :bottom_right, :gold_dark, width: 9
        rim :top_left, :gold_light, width: 7
        outline :ink, width: 5
      end
      rivet bx + 23, 352
      rivet bx + 23, 414
    end
    layer do
      rect 72, 254, 368, 32, :gold, radius: 8
      rim :bottom, :gold_dark, width: 9
      rim :top, :gold_light, width: 6
      outline :ink, width: 5
    end
    # lock
    layer do
      polygon [[214, 252], [298, 252], [298, 322], [256, 352], [214, 322]], :iron, radius: 14
      rim :bottom_right, :iron_dark, width: 10
      rim :top_left, :iron_light, width: 7
      outline :ink, width: 6
    end
    circle 256, 290, 12, :ink
    polygon [[250, 292], [262, 292], [267, 322], [245, 322]], :ink, radius: 3
    outline :ink, width: 6
    shadow alpha(:ink, 0.4), dy: 14, blur: 10
  end
  # glints
  star 206, 202, 20, :white, points: 4, inner: 0.22
  star 336, 192, 14, :white, points: 4, inner: 0.22
  star 100, 268, 14, :white, points: 4, inner: 0.22
end

# ---- wizard
part(:sleeve) do
  layer do
    blob [[206, 268], [170, 290], [128, 340], [132, 376], [170, 384], [206, 350], [226, 310]], :robe
    rim :bottom, :robe_dark, width: 16, soft: 5
    outline :ink, width: 6
  end
  layer do
    polyline [[136, 334], [152, 360], [180, 374]], :gold, width: 14
    outline :ink, width: 5
  end
  layer do
    circle 138, 370, 21, :skin
    rim :bottom, darken(:skin, 0.18), width: 7
    outline :ink, width: 6
  end
end

part(:staff) do |glow|
  layer do
    polyline [[0, -170], [3, -60], [-3, 40], [0, 122]], :wood, width: 15
    line(-4, -160, -4, 114, :wood_light, width: 4)
    curve [[-4, -160], [-34, -186], [-28, -226]], :wood, width: 13
    curve [[4, -160], [34, -186], [28, -226]], :wood, width: 13
    outline :ink, width: 6
  end
  layer do
    circle 0, -208, 25, radial(:white, :gem_light, :gem, at: [0.38, 0.35], r: 0.7)
    outline :ink, width: 5
    shadow :gem_light, dx: 0, dy: 0, blur: 9 + 5 * glow
  end
end

part(:wizard) do |t, blink|
  bob = wave(t, 5)
  layer do
    # shoes stay planted
    mirror do
      layer do
        ellipse 168, 436, 84, 44, :wood
        rim :bottom, :wood_dark, width: 12, soft: 3
        outline :ink, width: 6
      end
    end
    # robe squashes about the ground
    scale(1 - wave(t, 0.008), 1 + wave(t, 0.018), about: [256, 450]) do
      layer do
        path "M206 254 Q256 236 306 254 Q336 330 362 436 Q310 456 256 454 Q202 456 150 436 Q176 330 206 254 Z", :robe
        rim :bottom_right, :robe_dark, width: 30, soft: 10
        rim :left, :robe_light, width: 8, soft: 3
        inside do
          curve [[232, 340], [220, 400], [206, 460]], :robe_dark, width: 6
          curve [[292, 340], [304, 400], [314, 460]], :robe_dark, width: 6
          curve [[140, 420], [200, 437], [256, 440], [312, 437], [372, 420]], :gold, width: 14
          star 196, 402, 9, :gold_light
          star 316, 402, 9, :gold_light
          star 256, 384, 11, :gold_light
        end
        outline :ink, width: 6
      end
    end
    at(0, -bob) do
      at(0, wave(t, 3, phase: 0.25)) do
        at(126, 340) { rotate(wave(t, 3) - 5, about: [0, 30]) { staff wave(t) } }
        mirror { sleeve }
      end
      # head
      layer do
        mirror { ellipse 176, 196, 32, 42, :skin }
        ellipse 188, 146, 136, 122, :skin
        rim :right, darken(:skin, 0.16), width: 14, soft: 5
        outline :ink, width: 6
      end
      # beard
      layer do
        rotate(wave(t, 2, phase: 0.25), about: [256, 220]) do
          blob [[190, 206], [222, 226], [256, 220], [290, 226], [322, 206], [326, 262], [296, 318], [256, 366], [216, 318], [186, 262]], :beard
        end
        rim :bottom_right, :beard_sh, width: 16, soft: 4
        inside do
          curve [[226, 268], [234, 304], [252, 336]], :beard_sh, width: 5
          curve [[284, 262], [282, 296], [268, 322]], :beard_sh, width: 5
        end
        outline :ink, width: 6
      end
      mirror do
        layer do
          rotate(-8, about: [228, 236]) { blob [[256, 226], [226, 222], [190, 246], [222, 254], [256, 242]], :beard }
          outline :ink, width: 5
        end
        ellipse 192, 214, 24, 13, alpha(:blush, 0.6)
        if blink
          curve [[208, 193], [220, 200], [232, 193]], :ink, width: 5
        else
          ellipse 209, 176, 22, 32, :ink
          circle 217, 185, 5, :white
        end
      end
      layer do
        ellipse 240, 202, 32, 28, lighten(:blush, 0.25)
        rim :bottom, :blush, width: 7
        outline :ink, width: 5
      end
      # hat
      at(0, -20) do
        rotate(wave(t, 1.5, phase: 0.25), about: [256, 170]) do
          layer do
            path "M186 166 Q204 96 232 58 Q262 14 326 40 Q346 52 330 66 Q300 58 298 84 Q314 124 326 166 Z", :robe
            rim :right, :robe_dark, width: 24, soft: 7
            rim :left, :robe_light, width: 8, soft: 3
            inside do
              curve [[176, 142], [256, 160], [336, 142]], :gold, width: 24
              star 246, 100, 19, :gold_light, radius: 2
            end
            outline :ink, width: 6
          end
          layer do
            blob [[146, 172], [196, 154], [256, 164], [316, 154], [366, 172], [318, 190], [256, 194], [194, 190]], :robe
            rim :bottom, :robe_dark, width: 11, soft: 3
            rim :top, :robe_light, width: 5
            outline :ink, width: 6
          end
        end
      end
    end
    outline :ink, width: 4
    shadow alpha(:ink, 0.35), dx: 8, dy: 8, blur: 7
  end
end

vector :wizard, 512, 512, origin: [256, 456], fps: 6 do
  frames(:idle, 4) do |i, t|
    ellipse 92, 432, 328, 64, radial(alpha(:ink, 0.75), alpha(:ink, 0.45), alpha(:ink, 0))
    scale(0.95, about: [256, 470]) { wizard t, i == 3 }
  end
end

# ---- gem
vector :gem, 256, 256 do
  c = 128
  layer do
    layer do
      polygon [[128, 34], [186, 82], [186, 162], [128, 222], [70, 162], [70, 82]], :gem, radius: 5
      inside do
        polygon [[128, 34], [70, 82], [100, 98], [128, 80]], :gem_pale
        polygon [[128, 34], [186, 82], [156, 98], [128, 80]], :gem_light
        polygon [[70, 82], [100, 98], [100, 150], [70, 162]], :gem_light
        polygon [[186, 82], [156, 98], [156, 150], [186, 162]], :gem_dark
        polygon [[70, 162], [100, 150], [128, 172], [128, 222]], :gem
        polygon [[186, 162], [156, 150], [128, 172], [128, 222]], :gem_deep
        polygon [[128, 80], [156, 98], [156, 150], [128, 172], [100, 150], [100, 98]], linear(:gem_light, :gem, :gem_dark, dir: 60)
        polygon [[100, 98], [128, 80], [138, 86], [100, 132]], alpha(:white, 0.55)
      end
      outline :ink, width: 8
      shadow :gem_light, dx: 0, dy: 0, blur: 6
    end
    shadow :gem_light, dx: 0, dy: 0, blur: 14
  end
  star 92, 70, 17, :white, points: 4, inner: 0.2
  star 164, 178, 9, :white, points: 4, inner: 0.2
end
variant :gem_ruby, of: :gem, recolor: { gem: :ruby, gem_dark: :ruby_dark, gem_light: :ruby_light, gem_deep: :ruby_deep, gem_pale: :ruby_pale }

sheet :treasure, [:chest, :wizard, :gem, :gem_ruby], padding: 8
