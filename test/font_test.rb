# frozen_string_literal: true

require "minitest/autorun"
require "chunky_png"
require "tmpdir"
require_relative "../lib/eggtempera/cli"
require_relative "tiny_font"

class FontTest < Minitest::Test
  parallelize_me!

  FONT = TinyFont.build("A" => [100, 0, 600, 700, 700], "B" => [0, 0, 400, 500, 400], "e" => [0, 0, 100, 100, 100], "\u0301" => [0, 0, 100, 100, 100])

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

  def test_icon_fonts
    icons = TinyFont.build("\uE0A0" => [100, 0, 600, 700, 700])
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
