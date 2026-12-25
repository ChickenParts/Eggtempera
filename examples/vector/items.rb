# High-resolution items. Shade with `rim` and `inside`, then `outline` the layer.
palette ink: "#1b1530", white: "#ffffff", glass: "#d8ecff", cork: "#c08552"
ramp :gold, "#f2b632"
ramp :magic, "#c2417c"
ramp :steel, "#9fb3c8"
ramp :royal, "#3b5dc9"
ramp :leather, "#8a4b2a"

vector :potion, 512, 512 do
  layer do
    layer do                                              # glass
      circle 256, 320, 140, :glass
      rect 212, 110, 88, 110, :glass
      rim :right, "#9dbbe0", width: 16, soft: 4
      inside do                                           # liquid
        blob [[90, 300], [180, 286], [256, 304], [340, 318], [430, 296], [440, 480], [80, 480]],
             linear(:magic_light, :magic, :magic_dark)
        curve [[90, 300], [180, 286], [256, 304], [340, 318], [430, 296]], lighten(:magic_light, 0.4), width: 8
        [[210, 380, 14], [300, 360, 20], [270, 420, 10], [330, 400, 9], [236, 340, 8]].each do |x, y, r|
          circle x, y, r, alpha(:white, 0.35)
        end
      end
    end
    rect 196, 96, 120, 30, :glass, radius: 12
    layer do
      polygon [[222, 48], [290, 48], [282, 100], [230, 100]], :cork, radius: 10
      rim :right, darken(:cork, 0.3), width: 14
    end
    outline :ink, width: 12
  end
  arc 256, 320, 112, 230, 305, alpha(:white, 0.8), width: 16
  arc 256, 320, 112, 318, 324, alpha(:white, 0.8), width: 16
end

vector :sword, 512, 512 do
  rotate 45 do
    layer do
      layer do                                            # blade
        polygon [[256, 0], [290, 48], [290, 350], [222, 350], [222, 48]], :steel
        inside { rect 256, 0, 40, 360, :steel_dark }
        inside { rect 222, 0, 10, 360, :steel_light }
        line 256, 70, 256, 330, lighten(:steel_light, 0.5), width: 6
      end
      layer do                                            # grip
        rect 238, 370, 36, 100, :leather
        inside { 5.times { |i| line 230, 392 + i * 20, 282, 376 + i * 20, :leather_dark, width: 7 } }
      end
      layer do                                            # guard and pommel
        blob [[160, 340], [256, 352], [352, 340], [360, 368], [256, 384], [152, 368]], :gold
        circle 256, 482, 26, :gold
        rim :bottom, :gold_dark, width: 10
        rim :top, :gold_light, width: 6
      end
      circle 256, 367, 13, :magic
      outline :ink, width: 10
    end
  end
end

vector :shield, 512, 512, origin: [256, 256] do
  outer = "M256 40 C320 80 390 92 440 92 C446 270 390 400 256 474 C122 400 66 270 72 92 C122 92 192 80 256 40Z"
  layer do
    path outer, :steel
    rim :bottom_right, :steel_dark, width: 14
    rim :top_left, :steel_light, width: 10
    layer do
      scale(0.8) { path outer, :royal }
      inside { rect 256, 0, 256, 512, :royal_dark }
      star 256, 246, 104, :gold, inner: 0.48, radius: 14
      inside(:gold) { polygon [[256, 246], [256, 130], [420, 180], [420, 420], [256, 420]], alpha(:gold_dark, 0.55) }
    end
    outline :ink, width: 12
    shadow "#00000060", dy: 10, blur: 6
  end
end

vector :coin, 256, 256, fps: 10 do
  frames :spin, 8 do |_i, t|
    turn = Math.cos(t * 2 * Math::PI)
    w = [turn.abs, 0.1].max
    layer do
      at(turn.positive? ? 8 : -8, 0) { scale(w, 1, about: [128, 128]) { circle 128, 128, 100, :gold_dark } }  # the edge
      layer do
        scale w, 1 do
          circle 128, 128, 100, linear(:gold_light, :gold)
          circle 128, 128, 76, :gold, outline: :gold_dark, width: 6
          star 128, 128, 52, :gold_light, radius: 6
        end
      end
      outline :ink, width: 8
    end
  end
end

sheet :items, padding: 8
