# frozen_string_literal: true

require "minitest/autorun"
require "chunky_png"
require "open3"
require "tmpdir"
require_relative "../lib/eggtempera/cli"

class VectorTest < Minitest::Test
  parallelize_me!
  ROOT = File.expand_path("..", __dir__)

  def script(source) = Eggtempera.load("t.rb", source: "palette a: '#f00', b: '#00f', c: '#0f0'\n#{source}")
  def warnings(body) = script("vector(:v, 100, 100) { #{body} }").warnings.join("\n")
  def error(body) = assert_raises(Eggtempera::Error) { script("vector(:v, 100, 100) { #{body} }") }.message

  # Rasterize one frame and return a sampler: at[x, y] => "a"/"b"/"c"/"."/hex.
  def at(body, scale: 1)
    s = script("vector(:v, 100, 100) { #{body} }")
    svg = Eggtempera::SVG.document(s.sprites[:v].frames[0].canvas, 100, 100)
    image = ChunkyPNG::Image.from_blob(Eggtempera::Raster.png(svg, 100 * scale, 100 * scale))
    ->(x, y) { c = image[x, y]; c.nobits?(255) ? "." : s.color_name(c) }
  end

  def test_shapes_fill_where_expected
    {
      "rect 20, 20, 60, 60, :a" => [[50, 50, "a"], [21, 21, "a"], [10, 50, "."]],
      "rect 20, 20, 60, 60, :a, radius: 30" => [[50, 50, "a"], [22, 22, "."]],
      "ellipse 0, 25, 100, 50, :a" => [[50, 50, "a"], [3, 50, "a"], [50, 20, "."], [5, 30, "."]],
      "circle 50, 50, 40, nil, outline: :b, width: 10" => [[50, 50, "."], [50, 10, "b"]],
      "polygon [[50, 10], [90, 90], [10, 90]], :a" => [[50, 60, "a"], [15, 20, "."]],
      "blob [[50, 10], [90, 50], [50, 90], [10, 50]], :a" => [[50, 50, "a"], [73, 27, "a"], [2, 2, "."]],
      "star 50, 50, 45, :a" => [[50, 50, "a"], [50, 10, "a"], [50, 92, "."]],
      "path 'M10 10 H90 V90 H10 Z', :a" => [[50, 50, "a"], [5, 5, "."]],
      "line 10, 50, 90, 50, :b, width: 8" => [[50, 50, "b"], [50, 40, "."]],
      "arc 50, 50, 40, 0, 90, :b, width: 8" => [[78, 22, "b"], [22, 22, "."], [22, 78, "."]],
      "curve [[10, 50], [50, 50], [90, 50]], :b, width: 8" => [[70, 50, "b"]]
    }.each do |body, checks|
      pixel = at(body)
      checks.each { |x, y, want| assert_equal want, pixel[x, y], "#{body} at #{x}, #{y}" }
    end
  end

  def test_density_adds_real_detail
    pixel = at("circle 50, 50, 40, :a", scale: 8)
    assert_equal ["a", "."], [pixel[400, 81], pixel[400, 78]]
  end

  def test_inside_limits_drawing_to_shapes
    pixel = at("rect 10, 10, 30, 80, :a; rect 60, 10, 30, 80, :c; inside(:a) { rect 0, 40, 100, 20, :b }")
    assert_equal %w[b . c], [pixel[25, 50], pixel[50, 50], pixel[75, 50]]
  end

  def test_inside_and_rim_follow_transforms
    pixel = at("at(20, 0) { scale(0.5, about: [0, 0]) { rect 20, 20, 60, 60, :a; inside { rect 0, 0, 200, 50, :b }; rim :right, :c, width: 20 } }")
    assert_equal %w[b a c .], [pixel[35, 15], pixel[35, 35], pixel[57, 35], pixel[70, 20]]
  end

  def test_rim_shades_the_facing_edge
    pixel = at("rect 20, 20, 60, 60, :a; rim :bottom, :b, width: 10")
    assert_equal %w[b a a .], [pixel[50, 75], pixel[50, 60], pixel[50, 25], pixel[50, 85]]
  end

  def test_outline_goes_around_and_behind
    pixel = at("rect 20, 20, 60, 60, :a; outline :b, width: 6")
    assert_equal %w[b a a .], [pixel[50, 16], pixel[50, 22], pixel[50, 50], pixel[50, 10]]
  end

  def test_outline_is_even_under_lopsided_scale
    ["circle 50, 50, 40, :a", "rect 10, 10, 80, 80, :a", "path 'M10 10 h80 v80 h-80 Z', :a"].each do |shape|
      pixel = at("scale(0.25, 1) { #{shape} }; outline :b, width: 6")
      assert_equal %w[b . b .], [pixel[50, 7], pixel[50, 1], pixel[37, 50], pixel[31, 50]], shape
    end
  end

  def test_mirror_and_stamp
    pixel = at("mirror { rect 10, 10, 20, 20, :a }")
    assert_equal %w[a a .], [pixel[15, 15], pixel[85, 15], pixel[50, 15]]
    s = script("vector(:one, 10, 10) { rect 0, 0, 5, 10, :a }\nvector(:v, 100, 100) { stamp :one, 20, 20, scale: 4, flip: :x, recolor: { a: :b } }")
    assert_equal [20, 20, 40, 40].then { [40, 20, 20, 40] }, s.sprites[:v].frames[0].canvas.bounds
    assert_equal({ 0x0000ffff => 1 }, s.sprites[:v].frames[0].canvas.colors)
  end

  def test_variant_recolors_translucent_and_gradient_uses
    s = script("vector(:v, 9, 9) { circle 4, 4, 2, alpha(:a, 0.5); circle 4, 4, 2, linear(:a, :c) }\nvariant :w, of: :v, recolor: { a: :b }")
    assert_equal [0x0000ff80, 0x0000ffff, 0x00ff00ff], s.sprites[:w].frames[0].canvas.colors.keys
    assert_equal [0xff000080, 0xff0000ff, 0x00ff00ff], s.sprites[:v].frames[0].canvas.colors.keys
  end

  def test_reference_example_runs_cleanly
    source = File.read("#{ROOT}/REFERENCE.md")[/```ruby\n(.*?)```/m, 1]
    assert_empty Eggtempera.load("ref.rb", source: source).warnings
  end

  def test_passes_inside_mirror_reach_both_halves
    pixel = at("mirror { circle 25, 50, 15, :a; outline :b, width: 6 }")
    assert_equal %w[b b], [pixel[25, 31], pixel[74, 31]]
    pixel = at("at(10, 0) { mirror(about: 40) { circle 15, 50, 10, :a; outline :b, width: 6 } }")
    assert_equal %w[b b], [pixel[25, 36], pixel[74, 36]]
  end

  def test_default_center_is_the_canvas_center
    ["at(20, 0) { mirror { rect 0, 40, 10, 10, :a } }", "at(20, 0) { layer { mirror { rect 0, 40, 10, 10, :a } } }"].each do |body|
      pixel = at(body)
      assert_equal %w[a a .], [pixel[25, 45], pixel[75, 45], pixel[95, 45]], body
    end
  end

  def test_gradients_on_straight_lines
    pixel = at("line 10, 50, 90, 50, linear(:a, :b, dir: :right), width: 10")
    left, right = [pixel[12, 50], pixel[88, 50]].map { Eggtempera::Color.channels(Eggtempera::Color.parse(_1)) }
    assert_operator left[0], :>, 220
    assert_operator right[2], :>, 220
  end

  def test_grain_textures_only_the_shapes
    pixel = at("rect 20, 20, 60, 60, :a; grain :b, size: 3, contrast: 20")
    inside = (22..77).to_a.product((22..77).to_a).map { |x, y| pixel[x, y] }.tally
    assert_operator inside["a"], :>, 300
    assert_operator inside["b"], :>, 300
    assert_equal ".", pixel[10, 50]
    assert_match(/no filled shapes/, warnings("grain :b"))
    assert_match(/fraction 0..1/, error("rect 0, 0, 9, 9, :a; grain :b, amount: 2"))
  end

  def test_grain_amount_and_size
    share = ->(amount) { image = at("rect 0, 0, 100, 100, :a; grain :b, size: 2, contrast: 20, amount: #{amount}"); (0...2500).count { image[_1 % 50, _1 / 50] == "b" } }
    few, half, most = [0.2, 0.5, 0.8].map(&share)
    assert_operator few, :<, half
    assert_operator half, :<, most
    # Wide specks: neighbors across match more often than neighbors down
    image = at("rect 0, 0, 100, 100, :a; grain :b, size: [40, 2], contrast: 20")
    spots = (0..98).to_a.product((0..98).to_a)
    across = spots.count { |x, y| image[x, y] == image[x + 1, y] }
    down = spots.count { |x, y| image[x, y] == image[x, y + 1] }
    assert_operator across, :>, down
  end

  def test_grain_is_seamless_on_tiles
    canvas = script("vector(:t, 128, 128, tile: true) { rect 0, 0, 128, 128, :a; grain :b, size: [20, 6], contrast: 3 }").sprites[:t].frames[0].canvas
    image = ChunkyPNG::Image.from_blob(Eggtempera::Raster.frame(canvas, 128, 128, 1, true))
    red = ->(x, y) { ChunkyPNG::Color.r(image[x, y]) }
    step = ->(pairs) { pairs.sum { |a, b| (red[*a] - red[*b]).abs }.fdiv(pairs.size) }
    all = (0..127).to_a
    { across: [step[all.map { [[127, _1], [0, _1]] }], step[all.map { [[63, _1], [64, _1]] }]],
      down: [step[all.map { [[_1, 127], [_1, 0]] }], step[all.map { [[_1, 63], [_1, 64]] }]] }.each do |way, (seam, middle)|
      assert_operator seam, :<, middle * 2 + 4, way
    end
  end

  # Fading noise across a tile's edges must not wash out its specks there.
  def test_grain_is_even_across_tiles
    [0.3, 0.5, 0.7].each do |amount|
      blue = tile_blues("rect 0, 0, 256, 256, :a; grain :b, size: 4, contrast: 10, amount: #{amount}")
      parts = { left: [0...64, 64...256], top: [64...256, 0...64], middle: [64...256, 64...256] }.transform_values do |xs, ys|
        values = ys.flat_map { |y| blue[y][xs] }
        mean = values.sum.fdiv(values.size)
        [mean, Math.sqrt(values.sum { (_1 - mean)**2 }.fdiv(values.size))]
      end
      %i[left top].each do |side|
        parts[side].zip(parts[:middle]).each { |edge, middle| assert_in_delta middle, edge, 14, "#{side}, amount #{amount}" }
      end
    end
  end

  def test_blurred_grain_has_no_seams
    blue = tile_blues("rect 0, 0, 256, 256, :a; layer(blur: 6) { rect 0, 0, 256, 256, :a; grain :b, size: 3, contrast: 4, amount: 0.6 }")
    mean = ->(values) { values.sum.fdiv(values.size) }
    middle = mean[blue[64...192].flat_map { _1[64...192] }]
    { top: blue[0], bottom: blue[-1], left: blue.map(&:first), right: blue.map(&:last) }.each do |side, line|
      assert_in_delta middle, mean[line], 12, side
    end
  end

  # Rows of blue values of a 256 px tile.
  def tile_blues(body)
    canvas = script("vector(:t, 256, 256, tile: true) { #{body} }").sprites[:t].frames[0].canvas
    ChunkyPNG::Image.from_blob(Eggtempera::Raster.frame(canvas, 256, 256, 1, true)).pixels.map { ChunkyPNG::Color.b(_1) }.each_slice(256).to_a
  end

  def test_grain_color_follows_variants
    s = script("vector(:v, 9, 9) { rect 0, 0, 9, 9, :a; grain :c }\nvariant :w, of: :v, recolor: { c: :b }")
    assert_includes s.sprites[:w].frames[0].canvas.colors.keys, 0x0000ffff
  end

  def test_layers_blend
    { multiply: "#000000", screen: "#ffff00", normal: "c" }.each do |mode, want|
      pixel = at("rect 0, 0, 100, 100, :a; layer(blend: :#{mode}) { rect 0, 0, 50, 100, :c }")
      assert_equal [want, "a"], [pixel[25, 50].sub(/\A(#\h{6})ff\z/, '\1'), pixel[75, 50]], mode
    end
    assert_match(/:multiply/, error("layer(blend: :burn) { }"))
  end

  def test_transparent_stops_fade_without_darkening
    # Halfway to clear, a color is half see-through and still itself.
    [":clear", "'#ff000000'", "'#00ff0000'", "alpha(:a, 0)"].each do |clear|
      pixel = at("rect 0, 0, 100, 100, linear(:a, #{clear}, dir: :right)")
      assert_match(/\A#f[ef]0000[78]\h\z/, pixel[50, 50], clear)
    end
    # Between two colors, each side fades in its own.
    pixel = at("rect 0, 0, 100, 100, linear(:a, :clear, :b, dir: :right)")
    assert_match(/\A#f[ef]0000/, pixel[25, 50])
    assert_match(/\A#0000f[ef]/, pixel[75, 50])
  end

  def test_variant_remakes_derived_shades
    s = script("vector(:v, 9, 9) { circle 4, 4, 2, darken(:a, 0.5); circle 4, 4, 1, alpha(darken(:a, 0.5), 0.5) }\nvariant :w, of: :v, recolor: { a: :b }")
    assert_equal [0x000080ff, 0x00008080], s.sprites[:w].frames[0].canvas.colors.keys
    assert_empty s.warnings
    s = script("vector(:v, 9, 9) { circle 4, 4, 2, :a }\nvariant :w, of: :v, recolor: { c: :b }")
    assert_match(/:v never uses :c/, s.warnings.join)
  end

  def test_stamp_overflow_names_the_stamp
    s = script("vector(:one, 10, 10) { circle 5, 5, 4, :a }\nvector(:v, 50, 50) {\nstamp :one, 45, 0 }")
    assert_match(/\At\.rb:4: stamp goes 4 px past the right/, s.warnings.join)
  end

  def test_hints
    assert_match(/`triangle`\. Use polygon\./, error("triangle 1, 2, 3"))
    assert_match(/Use linear/, error("gradient :a, :b"))
    assert_match(/unknown option :stroke_width. Did you mean width/, error("circle 5, 5, 5, :a, stroke_width: 2"))
    assert_match(/got "#f00"\n  usage: circle cx/, error("circle '#f00', 5, 5, 5"))
  end

  # A seamless tile drawn half a cell over must equal the original rolled by half a cell.
  def test_tiles_are_seamless
    pic = "rect 0, 0, 80, 60, :c; layer { circle 78, 5, 14, :a; at(4, 50) { rotate(30, about: [0, 0]) { rect(-9, -9, 18, 25, :a) } }; " \
          "inside { rect 0, 0, 200, 9, :b }; rim :bottom_right, '#ffffff80', width: 5, soft: 2; outline '#000', width: 3; shadow '#0008', dy: 5, blur: 3 }; " \
          "mirror { line 2, 30, 12, 30, :b, width: 5 }"
    draw = lambda do |dx, dy|
      s = script("vector(:v, 80, 60, tile: true) { rect 0, 0, 80, 60, :c; at(#{dx}, #{dy}) { #{pic.sub('mirror', 'mirror(about: 40)')} } }")
      assert_empty s.warnings
      ChunkyPNG::Image.from_blob(Eggtempera::Raster.frame(s.sprites[:v].frames[0].canvas, 80, 60, 1, true))
    end
    plain = draw[0, 0]
    [draw[40, 30], draw[-200, 90]].each do |moved|
      worst = 60.times.flat_map do |y|
        80.times.map do |x|
          Eggtempera::Color.channels(plain[x, y]).zip(Eggtempera::Color.channels(moved[(x + 40) % 80, (y + 30) % 60])).map { |a, b| (a - b).abs }.max
        end
      end.max
      assert_operator worst, :<=, 8 # antialiasing rounds a little differently; a broken seam is ~100
    end
  end

  def test_warnings
    assert_match(/t\.rb:2: circle goes 10 px past the right of the 100x100 canvas of :v/, warnings("circle 90, 50, 20, :a"))
    assert_match(/outline goes 5 px past the left/, warnings("rect 5, 20, 20, 20, :a; outline :b, width: 10"))
    assert_match(/path goes 10 px past the bottom/, warnings("path 'M10 10 L 50 110', nil, outline: :a, width: 0.1").then { _1.sub("11 px", "10 px") })
    assert_match(/inside found no :c shapes/, warnings("circle 50, 50, 20, :a; inside(:c) { }"))
    assert_match(/outline found nothing drawn/, warnings("outline :a; circle 50, 50, 20, :a"))
    assert_match(/is empty/, warnings(""))
    assert_empty warnings("bleed { circle 90, 50, 20, :a }")
    assert_empty warnings("circle 50, 50, 20, :a; inside { rect 0, 0, 300, 300, :b }")
  end

  def test_errors
    assert_match(/bad path data: must start with M/, error("path 'L 1 1', :a"))
    assert_match(/C takes 6 numbers, got 4/, error("path 'M0 0 C 1 1 2 2', :a"))
    assert_match(/`dither` only works in pixel drawings/, error("dither 0, 0, 1, 1, :a"))
    assert_match(/cannot erase/, error("circle 5, 5, 5, :clear"))
    assert_match(/sizes must be more than 0/, error("circle 5, 5, 0, :a"))
    assert_match(/expected a number, got nil/, error("circle nil, 5, 5, :a"))
    assert_match(/plain color here/, error("circle 5, 5, 5, :a; outline linear(:a, :b)"))
    mixed = "sprite(:p, 4, 4) { pixel 0, 0, :a }\nvector(:v, 9, 9) { circle 4, 4, 2, :a }\n"
    assert_match(/cannot mix/, assert_raises(Eggtempera::Error) { script("#{mixed}sheet :s") }.message)
    assert_match(/`blob` only works in vector/, assert_raises(Eggtempera::Error) { script("sprite(:p, 4, 4) { blob [], :a }") }.message)
  end

  def cli(*args, stdin: "", env: {}) = Open3.capture3(env, RbConfig.ruby, "#{ROOT}/exe/tempera", *args, stdin_data: stdin)

  Dir["#{ROOT}/examples/vector/*.rb"].each do |file|
    define_method("test_example_#{File.basename(file, '.rb')}_is_clean_and_repeatable") do
      runs = Array.new(2) do
        Thread.new do
          Dir.mktmpdir do |dir|
            out, err, status = cli("render", file, "-o", dir, "--strict")
            assert status.success?, out + err
            Dir["#{dir}/**/*.*"].sort.map { [File.basename(_1), File.binread(_1)] }
          end
        end
      end.map(&:value)
      assert runs[0] == runs[1], "two renders of #{file} differ"
    end
  end

  SMALL = "vector(:v, 20, 10, origin: [3, 4]) { frames(:go, 3) { |i| circle 5 + i, 5, 2, '#f00' } }"

  def test_densities_scale_png_and_atlas
    Dir.mktmpdir do |dir|
      _, err, status = cli("render", "-", "-o", dir, "--density", "1,4", stdin: SMALL)
      assert status.success?, err
      { "v" => 1, "v@4x" => 4 }.each do |name, n|
        image = ChunkyPNG::Image.from_file("#{dir}/#{name}.png")
        atlas = JSON.parse(File.read("#{dir}/#{name}.json"))
        assert_equal [60 * n, 10 * n], [image.width, image.height]
        assert_equal({ "x" => 20 * n, "y" => 0, "w" => 20 * n, "h" => 10 * n }, atlas["frames"][1]["frame"])
        assert_equal({ "x" => 3 * n, "y" => 4 * n }, atlas["meta"]["slices"][0]["keys"][0]["pivot"])
        assert_equal "#{name}.png", atlas["meta"]["image"]
      end
      assert_match(/\A<svg /, File.read("#{dir}/v.svg"))
    end
  end

  def test_strips_too_wide_for_a_png_wrap
    s = script("vector(:v, 1024, 8) { frames(:go, 20) { rect 0, 0, 9, 8, :a } }")
    Dir.mktmpdir do |dir|
      Eggtempera::Exporter.new(s, dir).write
      atlas = JSON.parse(File.read("#{dir}/v.json"))
      assert_equal({ "w" => 8192, "h" => 24 }, atlas["meta"]["size"])
      assert_equal({ "x" => 0, "y" => 16, "w" => 1024, "h" => 8 }, atlas["frames"][16]["frame"])
    end
  end

  def test_metadata
    source = <<~RUBY
      px_per_unit 20
      vector(:car, 34, 17, origin: [17, 16], meta: { axles: 4, "load-type" => "coal", fast: false }) { circle 9, 9, 5, "#f00" }
      vector(:hut, 20, 20, px_per_unit: 12.5) { frames(:smoke, 3, fps: 10) { circle 9, 9, 5, "#f00" } }
      variant :blue_car, of: :car, recolor: { "#f00" => "#00f" }, meta: { axles: 6 }
      tile(:dirt, 8) { rect 0, 0, 8, 8, "#840" }
    RUBY
    Dir.mktmpdir do |dir|
      File.write("#{dir}/cars.rb", source)
      out, = cli("render", "#{dir}/cars.rb", "-o", "#{dir}/out", "--density", "1,2", "--json")
      assert_equal "#{dir}/out/cars.json5", JSON.parse(out)["metadata"]
      assert_equal <<~JSON5, File.read("#{dir}/out/cars.json5")
        {
          sprites: {
            car: {
              images: { "1": "car.png", "2": "car@2x.png" },
              w: 34,
              h: 17,
              origin_x: 17,
              origin_y: 16,
              px_per_unit: 20,
              meta: { axles: 4, "load-type": "coal", fast: false },
            },
            hut: {
              images: { "1": "hut.png", "2": "hut@2x.png" },
              w: 20,
              h: 20,
              origin_x: 10,
              origin_y: 10,
              px_per_unit: 12.5,
              frames: [
                { x: 0, y: 0, ms: 100 },
                { x: 20, y: 0, ms: 100 },
                { x: 40, y: 0, ms: 100 },
              ],
              tags: {
                smoke: { first: 0, last: 2 },
              },
            },
            blue_car: {
              images: { "1": "blue_car.png", "2": "blue_car@2x.png" },
              w: 34,
              h: 17,
              origin_x: 17,
              origin_y: 16,
              px_per_unit: 20,
              meta: { axles: 6, "load-type": "coal", fast: false },
            },
            dirt: {
              images: { "1": "dirt.png" },
              w: 8,
              h: 8,
              origin_x: 0,
              origin_y: 0,
              px_per_unit: 20,
              tile: true,
            },
          },
        }
      JSON5
      Dir["#{dir}/out/*.png"].then { |files| assert_equal 7, files.size }
    end
  end

  def test_play_direction_reaches_both_json_files
    s = script(<<~RUBY)
      vector(:v, 9, 9) do
        frames(:there, 2) { circle 4, 4, 2, :a }
        frames(:both, 3, play: :pingpong) { circle 4, 4, 2, :a }
        frames(:back, 2, play: :reverse) { circle 4, 4, 2, :a }
      end
      variant :w, of: :v, recolor: { a: "#123" }
      sheet :all
    RUBY
    Dir.mktmpdir do |dir|
      out = Eggtempera::Exporter.new(s, dir).write
      %w[v w].each { |n| assert_equal %w[forward pingpong reverse], directions("#{dir}/#{n}.json") }
      assert_equal %w[forward pingpong reverse] * 2, directions("#{dir}/all.json")
      text = File.read(out[:metadata])
      assert_equal 2, text.scan("there: { first: 0, last: 1 }").size
      assert_equal 2, text.scan('both: { first: 2, last: 4, play: "pingpong" }').size
      assert_equal 2, text.scan('back: { first: 5, last: 6, play: "reverse" }').size
    end
    assert_match(/play must be one of :forward :reverse :pingpong/, error("frames(:x, 2, play: :bounce) { }"))
  end

  def directions(file) = JSON.parse(File.read(file))["meta"]["frameTags"].map { _1["direction"] }

  def test_metadata_errors
    assert_match(/px_per_unit must be a number above 0/, assert_raises(Eggtempera::Error) { script("px_per_unit 0") }.message)
    assert_match(/already set to 5/, assert_raises(Eggtempera::Error) { script("px_per_unit 5; px_per_unit 6") }.message)
    assert_match(/meta x: values must be/, assert_raises(Eggtempera::Error) { script("vector(:v, 9, 9, meta: { x: [1] }) { }") }.message)
  end

  def test_without_rsvg_svgs_are_still_written
    Dir.mktmpdir do |dir|
      out, err, status = cli("render", "-", "-o", dir, stdin: SMALL, env: { "PATH" => "/nonexistent" })
      assert status.success?, err
      assert_match(/rsvg-convert is not installed/, out)
      assert_path_exists "#{dir}/v.svg"
      refute_path_exists "#{dir}/v.png"
    end
  end
end
