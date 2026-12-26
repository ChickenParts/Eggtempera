# Text: a dialog box, a button sized to its label, and a font sheet for the game to write with.
palette ink: "#1a1c2c", paper: "#f4f4f4", gold: "#ffcd75", gold_dark: "#b86f50", blue: "#3b5dc9", blue_dark: "#29366f"

sprite :dialog, 128, 46 do
  rect 0, 0, width, height, :ink, radius: 3
  rect 1, 1, width - 2, height - 2, :blue_dark, outline: :paper, radius: 2
  text 7, 6, "HEN", :gold
  text 7, 15, "The sky is falling!\nQuick, tell Goose.", :paper, font: :big
end

part :button do |label|
  w = text_width(label, font: :big) + 12
  x = (width - w) / 2
  rect x, 1, w, 15, :gold_dark, radius: 3
  rect x, 1, w, 13, :gold, radius: 3
  text x + 6, 4, label, :ink, font: :big
end

sprite(:play, 64, 17) { button "Play" }
sprite(:options, 64, 17) { button "Options" }

font_sheet :big_font, :big, color: :paper, margin: 1 do
  inside { rect 0, height - 5, width, 5, :gold }
  outline :ink
end
