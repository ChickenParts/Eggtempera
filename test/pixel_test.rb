# frozen_string_literal: true

require "minitest/autorun"
require "chunky_png"
require "open3"
require "tmpdir"
require_relative "../lib/eggtempera/cli"

class PixelTest < Minitest::Test
  parallelize_me!
  ROOT = File.expand_path("..", __dir__)

  def script(source) = Eggtempera.load("t.rb", source: "palette a: '#f00', b: '#00f', c: '#0f0'\n#{source}")

  # Draw on a w x h sprite and return the picture as rows of a/b/c/. characters.
  def draw(body, w = 5, h = 5, frame: 0, kind: "sprite :s, #{w}, #{h}")
    s = script("#{kind} do\n#{body}\nend")
    s.sprites[:s].frames[frame].canvas.px.map { _1.zero? ? "." : s.color_name(_1) }.each_slice(w).map(&:join)
  end

  def error(source) = assert_raises(Eggtempera::Error) { script(source) }.message

  def test_shapes
    assert_equal %w[..... .aaa. .aaa. ..... .....], draw("rect 1, 1, 3, 2, :a")
    assert_equal %w[bbbbb baaab baaab baaab bbbbb], draw("rect 0, 0, 5, 5, :a, outline: :b")
    assert_equal %w[bbbbb b...b b...b b...b bbbbb], draw("rect 0, 0, 5, 5, nil, outline: :b")
    assert_equal %w[.aaa. aaaaa aaaaa aaaaa .aaa.], draw("rect 0, 0, 5, 5, :a, radius: 1")
    assert_equal %w[.aaa. aaaaa aaaaa aaaaa .aaa.], draw("circle 2, 2, 2, :a")
    assert_equal %w[..... ..a.. .aaa. ..a.. .....], draw("circle 2, 2, 1, :a")
    assert_equal %w[.aa. aaaa aaaa .aa.], draw("circle 1.5, 1.5, 1.5, :a", 4, 4)
    assert_equal %w[a.... .a... ..a.. ...a. ....a], draw("line 0, 0, 4, 4, :a")
    assert_equal %w[..a.. .aaa. aaaaa ..... .....], draw("polygon [[2, 0], [4, 2], [0, 2]], :a")
    assert_equal %w[.a. aaa a.a], draw("art 0, 0, \".x.\\nxxx\\nx.x\", 'x' => :a", 3, 3)
    assert_equal %w[.a. a.a aaa a.a a.a], draw("text 0, 0, 'a', :a", 3, 5)
  end

  def test_big_font
    assert_equal %w[a...... ....... a..aaaa a.a...a a.a...a a.a...a a..aaaa ......a ...aaa.],
                 draw("text 0, 0, 'ig', :a, font: :big", 7, 9)
    chars = (" ".."~").to_a
    assert_equal chars.sort, Eggtempera::Font::BIG.keys.sort
    shapes = chars.map { Eggtempera::Font.points(_1, :big).sort }
    assert_equal shapes, shapes.uniq
    Eggtempera::Font::BIG.each { |char, rows| assert rows.size <= 9 && rows.all? { _1.size <= 5 && _1.match?(/\A[.#]+\z/) }, char }
    assert_equal [1, 7, 7, 0], ["i", "ig", "ig\nW", ""].map { Eggtempera::Font.width(_1, :big) }
    assert_match(/font: :big has it/, error("sprite(:s, 9, 9) { text 0, 0, '@', :a }"))
    assert_match(/must be :small or :big/, error("sprite(:s, 9, 9) { text 0, 0, 'a', :a, font: :huge }"))
  end

  def test_passes
    assert_equal %w[..... ..b.. .bab. ..b.. .....], draw("pixel 2, 2, :a; outline :b")
    assert_equal %w[..... .bbb. .bab. .bbb. .....], draw("pixel 2, 2, :a; outline :b, corners: true")
    assert_equal %w[aab aab bbb], draw("rect 0, 0, 3, 3, :a; rim :bottom_right, :b", 3, 3)
    assert_equal %w[bbb bab bbb], draw("pixel 1, 1, :a; flood 0, 0, :b", 3, 3)
    assert_equal %w[bb bb], draw("rect 0, 0, 2, 2, :a; recolor a: :b", 2, 2)
  end

  def test_blocks
    assert_equal %w[.a.a.], draw("at(1, 0) { pixel 0, 0, :a; at(2, 0) { pixel 0, 0, :a } }", 5, 1)
    assert_equal %w[a..a], draw("mirror { pixel 0, 0, :a }", 4, 1)
    assert_equal %w[a...a], draw("at(1, 0) { mirror { pixel(-1, 0, :a) } }", 5, 1)
    assert_equal %w[.aa..], draw("at(1, 0) { mirror(about: 1) { pixel 0, 0, :a } }", 5, 1)
    assert_equal %w[a.a ... a.a], draw("mirror(:both) { pixel 0, 0, :a }", 3, 3)
    assert_equal %w[.bb.], draw("rect 1, 0, 2, 1, :a; inside { rect 0, 0, 4, 1, :b }", 4, 1)
    assert_equal %w[ab.], draw("pixel 0, 0, :a; pixel 1, 0, :c; inside(:c) { rect 0, 0, 3, 1, :b }", 3, 1)
    assert_equal %w[a.cbc], draw("pixel 0, 0, :a; layer { pixel 3, 0, :b; outline :c }", 5, 1)
  end

  def test_translucent_mirror_does_not_double_the_center
    s = script("sprite(:s, 3, 1) { mirror { rect 0, 0, 3, 1, '#ff000080' } }")
    assert_equal [0xff000080], s.sprites[:s].frames[0].canvas.px.uniq
  end

  def test_blend
    assert_equal 0x7f0080ff, Eggtempera::Color.over(0xff0000ff, 0x0000ff80) & 0xffffffff
    assert_equal 0xff000080, Eggtempera::Color.over(0, 0xff000080)
  end

  def test_tiles_wrap
    assert_equal %w[a..a], draw("line 3, 0, 4, 0, :a", 4, 4, kind: "tile :s, 4").first(1)
    assert_equal %w[.b.. bab. .b.. ....], draw("pixel 1, 1, :a; outline :b", 4, 4, kind: "tile :s, 4")
    assert_equal %w[ab.b b... .... b...], draw("pixel 0, 0, :a; outline :b", 4, 4, kind: "tile :s, 4")
  end

  def test_frames_start_from_the_base_picture
    body = "pixel 0, 0, :a; frames(:go, 2) { |i, t| pixel 1 + i, 0, :b }; frame(:hit, fps: 2) { pixel 0, 0, :c }"
    assert_equal %w[ab.], draw(body, 3, 1)
    assert_equal %w[a.b], draw(body, 3, 1, frame: 1)
    sprite = script("sprite(:s, 3, 1) { #{body} }").sprites[:s]
    assert_equal [[:go, 0, 1], [:hit, 2, 2]], sprite.tags
    assert_equal [125, 125, 500], sprite.frames.map(&:ms)
  end

  def test_stamp_part_and_variant
    s = script(<<~RUBY)
      part(:dots) { |x| pixel x, 0, :a; pixel x + 1, 0, :b }
      sprite(:one, 2, 2) { dots 0 }
      sprite(:two, 2, 2) { stamp :one, 0, 0, rotate: 90 }
      sprite(:three, 2, 2) { stamp :one, 0, 0, flip: :x, recolor: { a: :c } }
      variant :four, of: :one, recolor: { a: :c }
    RUBY
    names = ->(n) { s.sprites[n].frames[0].canvas.px.map { |c| c.zero? ? "." : s.color_name(c) }.join }
    assert_equal ["ab..", ".a.b", "bc..", "cb.."], %i[one two three four].map(&names)
  end

  def test_clipping_is_reported_once_per_line
    s = script("sprite(:s, 4, 4) {\nframes(:go, 3) { rect 2, 0, 4, 1, :a }\n}")
    assert_equal 1, s.warnings.size
    assert_match(/t\.rb:3: rect put 6 of 12 px outside the 4x4 canvas of :s over 3 calls/, s.warnings[0])
    assert_empty script("sprite(:s, 4, 4) { bleed { rect 2, 0, 4, 1, :a } }").warnings
    assert_empty script("sprite(:s, 4, 4) { pixel 0, 0, :a; rect 2, 0, 4, 1, :clear }").warnings
    assert_match(/is empty/, script("sprite(:s, 4, 4) { }").warnings[0])
  end

  def test_drawing_after_frames_is_reported
    s = script("sprite(:s, 4, 4) {\nframes(:go, 2) { pixel 1, 1, :a }\noutline :b\n}")
    assert_match(/t\.rb:4: outline after the last frame block of :s has no effect/, s.warnings.join)
    assert_empty script("sprite(:s, 4, 4) { frame(:x) { pixel 1, 1, :a }; pixel 0, 0, :b; frame(:y) { pixel 1, 1, :a } }").warnings
  end

  def test_silent_no_ops_are_reported
    warn = ->(body) { script("sprite(:s, 8, 8) { rect 1, 1, 6, 6, :a; rect 3, 3, 3, 3, :b; #{body} }").warnings.join }
    assert_match(/rim found no left edge/, warn.("inside(:b) { rim :left, :c }"))
    assert_match(/recolor found no :c pixels/, warn.("recolor c: :a"))
    assert_match(/inside found no :c pixels/, warn.("inside(:c) { pixel 1, 1, :a }"))
    assert_empty warn.("rim :left, :c; recolor b: :c; inside(:c) { pixel 3, 3, :a }")
    assert_empty warn.("frames(:x, 2) { |i, t| pixel 0, 0, :c if i == 1; inside(:c) { pixel 0, 0, :a } }")
  end

  def test_parts_report_their_caller_and_reject_taken_names
    s = script("part(:dot) { |x|\npixel x, 0, :a }\nsprite(:s, 4, 4) {\ndot 1\ndot 9 }")
    assert_equal 1, s.warnings.size
    assert_match(/t\.rb:3 \(via t\.rb:6\): pixel/, s.warnings[0])
    %i[p test blob rect].each { |name| assert_match(/already a verb or Ruby method/, error("part(:#{name}) { }")) }
  end

  def test_internals_are_out_of_reach
    %w[group stroke shape paint add grid write].each do |name|
      assert_match(/unknown verb or variable `#{name}`/, error("vector(:s, 4, 4) { #{name} { } }"))
      assert_match(/unknown verb or variable `#{name}`/, error("sprite(:s, 4, 4) { #{name} 1 }"))
    end
    assert_match(/unknown verb or variable `build`/, error("build 1"))
    script("part(:shape) { @canvas = 1; pixel 0, 0, :a }; sprite(:s, 4, 4) { @frames = 2; shape }")
  end

  def test_part_defaults
    s = script("part(:dot) { |x, y = 1, *more, color: :a| pixel x, y, color }\nsprite(:s, 2, 2) { dot 0; dot 1, 0, color: :b }")
    assert_equal [".b", "a."], s.sprites[:s].frames[0].canvas.px.map { _1.zero? ? "." : s.color_name(_1) }.each_slice(2).map(&:join)
    # One array argument must not be spread over the parameters.
    script("part(:trail) { |points, color = :a| polyline points, color }\nsprite(:s, 4, 4) { trail [[0, 0], [3, 3]] }")
    assert_match(/dot: too many arguments \(got 3, max 2\)\n  usage: dot x, y = .../, error("part(:dot) { |x, y = 1| }\nsprite(:s, 2, 2) { dot 1, 2, 3 }"))
    assert_match(/dot: unknown option :colr/, error("part(:dot) { |x, color: :a| }\nsprite(:s, 2, 2) { dot 1, colr: :b }"))
  end

  def test_errors_teach
    assert_match(/t\.rb:3: unknown verb or variable `recct`. Did you mean rect\?/, error("sprite :s, 4, 4 do\nrecct 1, 1\nend"))
    assert_match(/unknown color :aa. Did you mean a\?/, error("sprite(:s, 4, 4) { pixel 0, 0, :aa }"))
    assert_match(/missing arguments \(got 2, need 5\)\n  usage: rect x, y/, error("sprite(:s, 4, 4) { rect 1, 1 }"))
    assert_match(/unknown option :raduis. Did you mean radius\?/, error("sprite(:s, 4, 4) { rect 1, 1, 1, 1, :a, raduis: 1 }"))
    assert_match(/only works inside a sprite/, error("rect 1, 1, 1, 1, :a"))
    assert_match(/expected a number, got nil/, error("sprite(:s, 4, 4) { pixel nil, 1, :a }"))
    assert_match(/character "z" at row 0, column 1/, error("sprite(:s, 4, 4) { art 0, 0, 'xz', 'x' => :a }"))
    assert_match(/unknown sprite :slmie. Did you mean slime\?/, error("sprite(:slime, 4, 4) { }; variant :v, of: :slmie, recolor: {}"))
    assert_match(/directly inside the sprite/, error("sprite(:s, 4, 4) { layer { frames(:x, 2) { } } }"))
    assert_match(/name must be a symbol/, error("sprite(:'../x', 4, 4) { }"))
    assert_match(/needs a block/, error("sprite :s, 4, 4"))
  end

  def test_reference_covers_every_verb_and_palette
    reference = File.read("#{ROOT}/REFERENCE.md").gsub('\|', "|")
    [Eggtempera::Script, Eggtempera::Painter, Eggtempera::VectorPainter].flat_map { _1.verbs.values }.each { |usage| assert_includes reference, "`#{usage}`" }
    Eggtempera::Color::BUILTIN.each { |name, colors| assert_includes reference, "`:#{name}`: #{colors.keys.join(' ')}" }
  end

  def test_use_shares_a_file
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/lib")
      File.write("#{dir}/lib/base.rb", "use 'colors.rb'\nSIDE = 4\npart(:box) { |c| rect 0, 0, SIDE, SIDE, c }\npart(:bad) { rect 0 }")
      File.write("#{dir}/lib/colors.rb", "use '../main.rb'\npalette a: '#f00'")
      main = "#{dir}/main.rb"
      load = ->(body) { File.write(main, "use 'lib/base.rb'\nuse 'lib/base.rb'\n#{body}") && Eggtempera.load(main) }
      assert_equal [0xff0000ff], load.("sprite(:s, SIDE, 4) { box :a }").sprites[:s].frames[0].canvas.px.uniq
      message = ->(body) { assert_raises(Eggtempera::Error) { load.(body) }.message }
      assert_match(%r{lib/base\.rb:4.*main\.rb:3}, message.("sprite(:s, 4, 4) { bad }"))
      assert_match(/main\.rb:3: use: no file at .*nope\.rb/, message.("use 'nope.rb'"))
      File.write("#{dir}/oops.rb", "\n1 / 0")
      assert_match(/oops\.rb:2: ZeroDivisionError/, message.("use 'oops.rb'"))
      File.write("#{dir}/oops.rb", "sprite(")
      assert_match(/SyntaxError/, message.("use 'oops.rb'"))
    end
  end

  def test_reference_example_runs
    source = File.read("#{ROOT}/REFERENCE.md")[/```ruby\n(.*?)```/m, 1]
    assert_empty Eggtempera.load("ref.rb", source: source).warnings
  end

  def cli(*args, stdin: "") = Open3.capture3("ruby", "#{ROOT}/exe/tempera", *args, stdin_data: stdin)

  def test_examples_render_cleanly_and_repeatably
    Dir["#{ROOT}/examples/pixel/*.rb"].each do |file|
      runs = Array.new(2) do
        Dir.mktmpdir do |dir|
          out, err, status = cli("render", file, "-o", dir, "--strict")
          assert status.success?, out + err
          Dir["#{dir}/**/*.*"].sort.map { File.binread(_1) }
        end
      end
      assert_equal(*runs)
    end
  end

  def test_sheet_pixels_match_the_atlas
    Dir.mktmpdir do |dir|
      out, = cli("render", "#{ROOT}/examples/pixel/slime.rb", "-o", dir, "--json")
      assert JSON.parse(out)["ok"]
      atlas = JSON.parse(File.read("#{dir}/slimes.json"))
      image = ChunkyPNG::Image.from_file("#{dir}/slimes.png")
      frames = Eggtempera.load("#{ROOT}/examples/pixel/slime.rb").sprites.values.flat_map(&:frames)
      assert_equal 15, atlas["frames"].size
      assert(atlas["frames"].each_slice(5).all? { |run| run.map { _1["frame"]["y"] }.uniq.size == 1 })
      atlas["frames"].zip(frames) do |entry, frame|
        x, y, w, h = entry["frame"].values_at("x", "y", "w", "h")
        assert_equal frame.canvas.px, image.crop(x, y, w, h).pixels
      end
      assert_equal({ "name" => "lava_slime_idle", "from" => 5, "to" => 8, "direction" => "forward" },
                   atlas["meta"]["frameTags"][2])
    end
  end

  def test_show_round_trips_as_art
    source = File.read("#{ROOT}/examples/pixel/knight.rb")
    art, _, status = cli("show", "-", "knight", stdin: source)
    assert status.success?
    again = Eggtempera.load("again.rb", source: "#{source}\nsprite :copy, 16, 16 do\n#{art}\nend")
    assert_equal again.sprites[:knight].frames[0].canvas.px, again.sprites[:copy].frames[0].canvas.px
  end

  def test_cli_errors
    out, _, status = cli("render", "-", "--json", stdin: "sprite(:s, 4, 4) {\n nil.foo }")
    refute status.success?
    assert_match(/\(stdin\):2: NoMethodError/, JSON.parse(out)["error"])
    _, err, status = cli("render", "-", stdin: "sprite(:s, 4 {")
    refute status.success?
    assert_match(/SyntaxError/, err)
    refute cli("render", "/nope.rb")[2].success?
  end
end
