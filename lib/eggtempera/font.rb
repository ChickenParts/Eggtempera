# frozen_string_literal: true

module Eggtempera
  # 3x5 pixel font. Each glyph is five octal digits, one per row, 4-2-1 = left-middle-right.
  module Font
    GLYPHS = {
      "A" => "25755", "B" => "65656", "C" => "34443", "D" => "65556", "E" => "74647",
      "F" => "74644", "G" => "34553", "H" => "55755", "I" => "72227", "J" => "11152",
      "K" => "55655", "L" => "44447", "M" => "57755", "N" => "65555", "O" => "25552",
      "P" => "65644", "Q" => "25563", "R" => "65655", "S" => "34216", "T" => "72222",
      "U" => "55557", "V" => "55522", "W" => "55775", "X" => "55255", "Y" => "55222",
      "Z" => "71247", "0" => "75557", "1" => "26227", "2" => "61247", "3" => "61216",
      "4" => "55711", "5" => "74616", "6" => "34757", "7" => "71122", "8" => "75757",
      "9" => "75716", " " => "00000", "." => "00002", "," => "00024", "!" => "22202",
      "?" => "61202", ":" => "02020", "-" => "00700", "+" => "02720", "/" => "11244",
      "%" => "51245", "(" => "12221", ")" => "42224", "=" => "07070", "_" => "00007",
      "'" => "22000", "#" => "57575", "*" => "05250", "<" => "12421", ">" => "42124"
    }.freeze

    module_function

    def width(string) = [string.lines(chomp: true).map(&:size).max.to_i * 4 - 1, 0].max

    # Points for a string, 4px per character and 6px per line. Yields unknown characters.
    def points(string)
      string.upcase.lines(chomp: true).each_with_index.flat_map do |line, row|
        line.each_char.with_index.flat_map do |char, col|
          glyph = GLYPHS[char] || yield(char)
          glyph.each_char.with_index.flat_map do |bits, y|
            (0..2).select { |x| bits.to_i[2 - x] == 1 }.map { |x| [col * 4 + x, row * 6 + y] }
          end
        end
      end
    end
  end
end
