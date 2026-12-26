# frozen_string_literal: true

require "minitest/autorun"
require "chunky_png"
require "tmpdir"
require_relative "../lib/eggtempera/cli"
require_relative "tiny_font"

class FontTest < Minitest::Test
  parallelize_me!

  FONT = TinyFont.build({ "A" => [100, 0, 600, 700, 700], "B" => [0, 0, 400, 500, 400], "e" => [0, 0, 100, 100, 100], "\u0301" => [0, 0, 100, 100, 100] })

  # Scripts live in their own folder with the font beside them.
  def script(source, font: FONT, load: 'font :f, "tiny.ttf"')
    Dir.mktmpdir do |dir|
      File.binwrite("#{dir}/tiny.ttf", font)
      Eggtempera.load("#{dir}/t.rb", source: "palette a: '#f00', b: '#00f', c: '#0f0'\n#{load}\n#{source}")
    end
  end

  def error(body, **) = assert_raises(Eggtempera::Error) { script("vector(:v, 100, 100) { #{body} }", **) }.message

  def at(body)
    s = script("vector(:v, 100, 100) { #{body} }")
    svg = Eggtempera::SVG.document(s.sprites[:v].frames[0].canvas, 100, 100)
    refute_match(/<text/, svg)
    image = ChunkyPNG::Image.from_blob(Eggtempera::Raster.png(svg, 100, 100))
    ->(x, y) { c = image[x, y]; c.nobits?(255) ? "." : s.color_name(c) }
  end

  def bounds(body) = script("vector(:v, 100, 100) { bleed { #{body} } }").sprites[:v].frames[0].canvas.bounds

  def test_letters_land_on_the_baseline
    pixel = at("text 10, 90, 'A', :a, size: 100, font: :f")
    assert_equal %w[a a . . .], [pixel[21, 88], pixel[68, 22], pixel[17, 50], pixel[72, 50], pixel[40, 92]]
  end

  def test_align_uses_the_width_with_spaces
    assert_equal [10, 20, 50, 70], bounds("text 0, 90, 'A', :a, size: 100, font: :f")
    assert_equal [25, 20, 50, 70], bounds("text 50, 90, 'A', :a, size: 100, font: :f, align: :center")
    assert_equal [0, 20, 50, 70], bounds("text 90, 90, 'A ', :a, size: 100, font: :f, align: :right")
    assert_equal [40, 20, 50, 70], bounds("text 0, 90, ' A', :a, size: 100, font: :f")
  end

  def test_lines_and_blank_lines
    assert_equal [1, 3, 5, 31], bounds("text 0, 10, \"A\\n\\nA\", :a, size: 10, font: :f")
  end

  def test_text_width
    { "AB" => 110, "AB  " => 170, "  " => 60, "B\nAA" => 140 }.each do |string, want|
      assert_equal [0, 0, want, 1], bounds("rect 0, 0, text_width(#{string.inspect}, size: 100, font: :f), 1, :a"), string.inspect
    end
    assert_equal [0, 0, 1, 1], bounds("rect 0, 0, 1 + text_width('', font: :f), 1, :a")
  end

  def test_passes_and_transforms_treat_letters_as_shapes
    pixel = at("text 10, 90, 'A', :a, size: 100, font: :f; inside { rect 0, 0, 100, 40, :b }; outline :c, width: 6")
    assert_equal %w[b a c .], [pixel[40, 30], pixel[40, 60], pixel[17, 50], pixel[10, 50]]
    pixel = at("scale(1, 0.5, about: [0, 0]) { text 10, 100, 'A', :a, size: 100, font: :f }; outline :c, width: 6")
    assert_equal %w[a c c], [pixel[40, 30], pixel[40, 11], pixel[17, 30]]
  end

  def test_overflow_is_reported
    s = script("vector(:v, 100, 100) { text 50, 90, 'A', :a, size: 100, font: :f }")
    assert_match(/text goes 10 px past the right/, s.warnings.join)
  end

  def test_installed_fonts_still_make_text
    s = script("vector(:v, 100, 100) { text 5, 50, 'hi', :a, bold: true }")
    svg = Eggtempera::SVG.document(s.sprites[:v].frames[0].canvas, 100, 100)
    assert_match(/<text x="5" y="50" font-size="32" font-family="sans-serif" text-anchor="start" font-weight="bold"/, svg)
  end

  def test_missing_characters
    assert_match(/font :f has no "x" "&"/, error("text 0, 50, 'xA&', :a, font: :f"))
    assert_match(/has no "Z"/, error("text_width('Z', font: :f)"))
    # é from e and its accent, either way it is written.
    refute_nil bounds("text 0, 50, \"\\u00e9e\\u0301\", :a, font: :f")
  end

  def test_mistakes_explain_themselves
    assert_match(/unknown font :g. Did you mean gg\?.*font :title/m, error("text 0, 50, 'A', :a, font: :g", load: 'font :gg, "tiny.ttf"'))
    assert_match(/unknown font nil/, error("text_width('A')"))
    assert_match(/bold: only works with installed fonts/, error("text 0, 50, 'A', :a, font: :f, bold: true"))
    assert_match(/write font: :f/, error("text 0, 50, 'A', :a, font: 'f'"))
    assert_match(/no file at .*nope.ttf/, error("", load: 'font :f, "nope.ttf"'))
    assert_match(/already defined/, error("", load: "font :f, 'tiny.ttf'\nfont :f, 'tiny.ttf'"))
  end

  def test_unusable_files
    { "hello" => /is not a .ttf/, "" => /is not a .ttf/, "wOF2" + FONT => /web font/, "ttcf" + FONT => /collection/,
      FONT.sub("glyf", "CBDT") => /no letter outlines/, FONT[0, 40] => /font: tiny.ttf/, FONT[0, 130] => /font: tiny.ttf/ }.each do |bytes, want|
      assert_match want, error("", font: bytes)
    end
    assert_match(/cut short/, error("", font: FONT[0..-41]))
  end

  KERNED = TinyFont.build({ "A" => [100, 0, 600, 700, 700], "B" => [-20, -100, 400, 500, 400], "g" => [0, -200, 300, 400, 350] }, kern: { "AB" => -150, "BA" => 60 })

  # Sets text the way a game would: from the metadata and the packed image, nothing else.
  def set_text(image, info, string, x, y, width, height)
    out = ChunkyPNG::Image.new(width, height)
    before = nil
    string.each_char do |char|
      c = info[:chars][char]
      x += info.dig(:kerning, before, char) || 0
      out.compose!(image.crop(c[:x], c[:y], c[:w], c[:h]), (x + c[:dx]).round, y + c[:dy]) if c[:w].positive?
      x += c[:advance]
      before = char
    end
    out
  end

  def export(s)
    Dir.mktmpdir do |dir|
      out = Eggtempera::Exporter.new(s, dir).write
      yield Eggtempera::Exporter.new(s, dir).everything[:fonts], ->(name) { ChunkyPNG::Image.from_file("#{dir}/#{name}.png") }, out, dir
    end
  end

  def test_font_sheet_sets_the_same_text
    s = script(<<~RUBY, font: KERNED)
      vector(:want, 300, 150) { text 10, 100, "AB gBA", :a, size: 100, font: :f }
      font_sheet :plain, :f, size: 100, color: :a
      font_sheet :roomy, :f, size: 100, color: :a, margin: 7, padding: 3
      font_sheet :loose, :f, size: 100, color: :a, kerning: false
    RUBY
    export(s) do |fonts, image|
      want = image[:want].pixels
      assert_equal({ "A" => { "B" => -15.0 }, "B" => { "A" => 6.0 } }, fonts[:plain][:kerning])
      %i[plain roomy].each { |n| assert_equal want, set_text(image[n], fonts[n], "AB gBA", 10, 100, 300, 150).pixels, n }
      refute fonts[:loose].key?(:kerning)
      refute_equal want, set_text(image[:loose], fonts[:loose], "AB gBA", 10, 100, 300, 150).pixels
      assert_equal [100, 120.0, 70, 20], fonts[:plain].values_at(:size, :line_height, :ascent, :descent)
      assert_equal [" ", "A", "B", "g"], fonts[:plain][:chars].keys
    end
  end

  def test_pixel_font_sheets_set_the_same_text
    %i[small big].each do |font|
      s = script("sprite(:want, 90, 20) { text 3, 4, 'Egg #1, jay!', :a, font: #{font.inspect} }\nfont_sheet :sheet, #{font.inspect}, color: :a, margin: 1")
      export(s) do |fonts, image|
        info = fonts[:sheet]
        assert_equal image[:want].pixels, set_text(image[:sheet], info, "Egg #1, jay!", 3, 4 + info[:size], 90, 20).pixels, font
      end
    end
  end

  def test_font_sheet_passes_and_files
    s = script("font_sheet(:out, :f, size: 100, chars: 'AB', margin: 10) { |c| outline(c == 'A' ? :b : :c, width: 10) }")
    export(s) do |fonts, image, out, dir|
      a, b = fonts[:out][:chars].values_at("A", "B")
      assert_equal %w[blue lime], [a, b].map { ChunkyPNG::Color.to_hex(image[:out][_1[:x] + 5, _1[:y] + _1[:h] - 25], false) }.map { { "#0000ff" => "blue", "#00ff00" => "lime" }[_1] }
      assert_equal %w[out.png out.svg preview t.json5], Dir.children(dir).sort
      assert_equal :font, out[:sheets][0][:kind]
      assert_match(/fonts: \{\n    out: \{\n      images: \{ "1": "out.png" \}/, File.read("#{dir}/t.json5"))
      assert_empty out[:warnings]
    end
  end

  def test_font_sheet_mistakes
    fails = ->(line) { assert_raises(Eggtempera::Error) { script(line) }.message }
    assert_match(/t.rb:3: font_sheet: unknown font :g/, fails["font_sheet :x, :g"])
    assert_match(/font :f has no "z"/, fails["font_sheet :x, :f, chars: 'Az'"])
    assert_match(/font :small has no "~"/, fails["font_sheet :x, :small, chars: 'a~'"])
    assert_match(/size: is for loaded fonts/, fails["font_sheet :x, :big, size: 9"])
    assert_match(/chars must be/, fails["font_sheet :x, :f, chars: ''"])
    assert_match(/none of the characters draw/, fails["font_sheet :x, :f, chars: ' '"])
    assert_match(/animation frames/, fails["font_sheet(:x, :f) { frames(:a, 2) { circle 4, 4, 1, :a } }"])
    assert_match(/unknown color :zip/, fails["font_sheet :x, :f, color: :zip"])
    assert_match(/built-in pixel font/, fails["font :big, 'tiny.ttf'"])
    assert_match(/already defined/, fails["font_sheet :x, :f\nfont_sheet :x, :f"])
    [["font_sheet(:x, :f, size: 50) { outline :b, width: 6 }", /goes 6 px past the letter cells of :x/], ["font_sheet(:x, :big) { pixel(-1, 0, :b) }", /puts \d+ px outside the letter cells of :x/]].each do |line, want|
      warnings = script(line).warnings
      assert_equal 1, warnings.size
      assert_match want, warnings[0]
    end
  end

  def test_icon_fonts
    icons = TinyFont.build({ "\uE0A0" => [100, 0, 600, 700, 700] })
    drawn = script("vector(:v, 100, 100) { text 0, 90, \"\\uE0A0\", :a, size: 100, font: :f }", font: icons)
    assert_equal [10, 20, 50, 70], drawn.sprites[:v].frames[0].canvas.bounds
  end

  # librsvg draws boxes or nothing for these, without complaint.
  def test_damaged_files_are_noticed_when_used
    head = FONT.index("\x5F\x0F\x3C\xF5".b)
    broken = FONT.dup.tap { _1[head + 6, 2] = "\0\0" } # 0 units per em
    assert_match(/text: .*may be damaged/, error("text 0, 50, 'A', :a, font: :f", font: broken))
    assert_match(/text: .*may be damaged/, error("text 0, 50, 'A', :a, font: :f", font: FONT.sub("hhea", "hhex")))
  end
end
