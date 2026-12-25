# A 16x16 character: symmetric body from shapes, asymmetric gear on top.
palette :sweetie16
ramp :steel, "#94b0c2"

sprite :knight, 16, 16, origin: [8, 15] do
  layer do
    mirror do
      rect 5, 2, 3, 6, :steel              # helmet
      rect 5, 8, 3, 4, :blue               # tunic
      rect 4, 8, 1, 3, :steel              # arms
      rect 5, 12, 2, 2, :charcoal          # legs
    end
    rect 6, 4, 4, 2, :black                # visor
    pixel 6, 4, :cyan
    pixel 9, 4, :cyan
    inside(:steel) do
      rim :right, :steel_dark
      line 5, 2, 7, 2, :steel_light
    end
    rect 5, 10, 6, 1, :yellow              # belt
    rect 7, 1, 2, 1, :red                  # plume
    outline :black
  end

  layer do                                 # sword
    line 13, 3, 13, 9, :white
    line 12, 10, 14, 10, :yellow
    pixel 13, 11, :orange
  end
  rect 1, 8, 4, 5, :red, outline: :black, radius: 1  # shield
  pixel 2, 10, :yellow
end
