# frozen_string_literal: true

module Eggtempera
  # font: what a game needs to set text, on a font sheet; chars: the character each sprite shows.
  Sheet = Struct.new(:name, :sprites, :padding, :font, :chars)

  # `self` at the top level of a script file.
  class Script
    include Verbs

    # files: this script and all it uses; errors are reported in the one that has the mistake.
    attr_reader :path, :files, :scale, :derived, :colors, :parts, :fonts, :sprites, :sheets

    def initialize(path)
      @path = path
      @files = [path]
      @colors = {}
      @derived = {}
      @parts = {}
      @fonts = {}
      @sprites = {}
      @sheets = {}
      @notes = []
      @clips = {}
      @expected = {}
      @overflows = {}
    end

    def run(source)
      stage.instance_eval(source, path, 1)
      fail!("script defines no drawings. Add: vector :name, 512, 512 do ... end") if sprites.empty? && sheets.empty?
      self
    end

    verb "palette :builtin   or   palette name: \"#rrggbb\", ...", def palette(builtin = nil, **custom)
      if builtin
        choose(builtin, Color::BUILTIN.keys)
        custom = Color::BUILTIN[builtin].merge(custom)
      end
      custom.each { |name, color| @colors[name.to_sym] = rgba(color) }
    end

    verb "ramp :name, \"#rrggbb\"", def ramp(name, color)
      base = rgba(color)
      dark, light = Color.ramp(base)
      @colors.merge!("#{name}_dark": dark, "#{name}": base, "#{name}_light": light)
    end

    verb "px_per_unit number", def px_per_unit(number)
      fail!("px_per_unit is already set to #{scale}. Give a drawing its own with `px_per_unit:`") if scale
      @scale = check_scale(number)
    end

    verb "font :name, \"file.ttf\"", def font(name, file)
      fail!("font: name must be a symbol like :title, got #{name.inspect}") unless name.is_a?(Symbol)
      fail!("font: #{name.inspect} is already defined") if fonts.key?(name)
      fail!("font: #{name.inspect} is a built-in pixel font, pick another name") if Font::SIZES.key?(name)
      # Next to the script, wherever it is run from.
      full = beside(file)
      fail!("font: no file at #{full}") unless File.file?(full)
      @fonts[name] = begin
        Typeface.new(full)
      rescue Error => e
        fail!("font: #{file} #{e.message}")
      end
    end

    verb "use \"file.rb\"", def use(file)
      # Next to the script that asks, wherever it is run from.
      full = beside(file)
      return if files.any? { File.expand_path(_1) == full }

      fail!("use: no file at #{full}") unless File.file?(full)
      files << full
      begin
        stage.instance_eval(File.read(full), full, 1)
      rescue Error
        raise
      rescue SyntaxError, StandardError => e
        line = e.backtrace_locations&.find { files.include?(_1.path) }
        raise Error.new("#{e.class}: #{e.message}", site: line ? "#{line.path}:#{line.lineno}" : site)
      end
    end

    verb "sprite(name, width, height, origin: [w/2, h/2], fps: 8, px_per_unit: nil, meta: {}) { ... }",
         def sprite(name, width, height, origin: nil, fps: 8, px_per_unit: nil, meta: {}, &block)
           build(name, width, height, origin, fps, false, px_per_unit, meta, &block)
         end

    verb "vector(name, width, height, origin: [w/2, h/2], fps: 8, tile: false, px_per_unit: nil, meta: {}) { ... }",
         def vector(name, width, height, origin: nil, fps: 8, tile: false, px_per_unit: nil, meta: {}, &block)
           choose(tile, [true, false])
           origin ||= [0, 0] if tile
           build(name, width, height, origin, fps, tile, px_per_unit, meta, VectorPainter, 4096, &block)
         end

    verb "tile(name, size, fps: 8, px_per_unit: nil, meta: {}) { ... }",
         def tile(name, size, fps: 8, px_per_unit: nil, meta: {}, &block)
           build(name, size, size, [0, 0], fps, true, px_per_unit, meta, &block)
         end

    verb "variant name, of: sprite, recolor: { from => to }, meta: {}", def variant(name, of:, recolor:, meta: {})
      claim(name)
      check_meta(meta)
      source = find_sprite(of) { |message| fail!("variant: #{message}") }
      swap = swaps(recolor)
      used = source.frames.flat_map { _1.canvas.colors.keys }.flat_map { [_1, _1 | 255] }
      recolor.each_key do |from|
        c = rgba(from)
        next if used.include?(c) || derived.each_value.any? { |inputs, _make| inputs.include?(c) }

        note("#{site}: variant: #{of.inspect} never uses #{from.inspect}, so recoloring it does nothing")
      end
      copy = source.dup
      copy.name = name
      copy.meta = source.meta.merge(meta.transform_keys(&:to_s))
      copy.frames = source.frames.map do |f|
        Frame.new(f.canvas.recolor(swap), f.tag, f.ms, f.play)
      end
      @sprites[name] = copy
    end

    verb "part(name) { |args| ... }", def part(name, &block)
      fail!("part: #{name.inspect} is already a verb or Ruby method, pick another name") if [Painter, VectorPainter].any? { _1.word?(name) } || Stage.method_defined?(name) || Stage.private_method_defined?(name)
      @parts[name] = block
    end

    verb "sheet name, [sprite, ...], padding: 1", def sheet(name, names = nil, padding: 1)
      claim(name)
      pad = int(padding)
      fail!("sheet: padding must be 0 or more") if pad.negative?
      list = (names || sprites.keys).map { |n| find_sprite(n) { |message| fail!("sheet: #{message}") } }
      fail!("sheet: no sprites to pack yet. Put sheet after the sprites") if list.empty?
      fail!("sheet: cannot mix pixel and vector drawings. Make one sheet of each") if list.map { !!_1.vector }.uniq.size > 1
      @sheets[name] = Sheet.new(name, list, pad)
    end

    verb "font_sheet(name, font, size: 32, color: \"#fff\", chars: \" \"..\"~\", margin: 0, padding: 1, kerning: true) { passes }",
         def font_sheet(name, font, size: nil, color: "#fff", chars: nil, margin: 0, padding: 1, kerning: true, &passes)
           claim(name)
           choose(kerning, [true, false])
           margin, padding = ints(margin, padding)
           fail!("font_sheet: margin and padding must be 0 or more") if margin.negative? || padding.negative?
           face = Font::SIZES.key?(font) ? font : fonts[font]
           known = fonts.keys + Font::SIZES.keys
           face || fail!("font_sheet: unknown font #{font.inspect}.#{Eggtempera.suggest(font, known)} Use :small, :big, or one loaded with font :title, \"title.ttf\"")
           fail!("font_sheet: size: is for loaded fonts; #{font.inspect} has one size") if size && face.is_a?(Symbol)
           size ||= 32
           fail!("font_sheet: size must be a number above 0, got #{size.inspect}") unless size.is_a?(Numeric) && size.real? && size.positive? && size.to_f.finite?
           begin
             list = sheet_chars(font, face, chars)
             @sheets[name] = FontSheet.new(self, name, font, face, size, list).sheet(color, margin, padding, kerning, &passes)
           rescue Error => e
             e.site ? raise : fail!("font_sheet: #{e.message}")
           end
           spill = spilled(name)
           note("#{site}: font_sheet: #{spill} the letter cells of #{name.inspect} and is cut off. Use a bigger margin:") if spill
         end

    def find_sprite(name)
      sprites[name] || yield("unknown sprite #{name.inspect}.#{Eggtempera.suggest(name, sprites.keys)} " \
                             "Defined so far: #{sprites.empty? ? 'none' : sprites.keys.map(&:inspect).join(' ')}")
    end

    def note(message) = @notes << message

    def expect(sprite, site, verb, problem, ok)
      key = [sprite, site, verb, problem]
      @expected[key] ||= ok
    end

    # Off-canvas drawing, merged per call site so animation loops report once.
    def clipped(sprite, call, site, width, height)
      entry = (@clips[[sprite, call.name, site]] ||= { clipped: 0, drawn: 0, calls: 0, size: "#{width}x#{height}" })
      entry[:clipped] += call.clipped
      entry[:drawn] += call.drawn
      entry[:calls] += 1
    end

    # Vector shapes past the edge: keep the worst distance per side.
    def overflow(sprite, site, over, width, height)
      entry = (@overflows[[sprite, site, "#{width}x#{height}"]] ||= {})
      entry.merge!(over) { |_, a, b| [a, b].max }
    end

    def warnings
      misses = @expected.reject { |_, ok| ok }.keys.map { |sprite, site, verb, problem| "#{site}: #{verb} #{problem} (in #{sprite.inspect})" }
      spills = @overflows.map do |(sprite, site, size), over|
        "#{site} goes #{over.map { |side, by| "#{by.ceil} px past the #{side}" }.join(', ')} of the #{size} canvas of " \
          "#{sprite.inspect} (wrap in `bleed { }` if intended)"
      end
      @notes + misses + spills + @clips.map do |(sprite, verb, site), e|
        times = e[:calls] > 1 ? " over #{e[:calls]} calls" : ""
        "#{site}: #{verb} put #{e[:clipped]} of #{e[:drawn]} px outside the #{e[:size]} canvas of " \
          "#{sprite.inspect}#{times} (wrap in `bleed { }` if intended)"
      end
    end

    def color_name(rgba) = colors.key(rgba)&.to_s || Color.hex(rgba)

    private

    def script = self

    def beside(file)
      asker = caller_locations.map(&:path).find { files.include?(_1) }
      File.expand_path(file.to_s, asker.nil? || asker == "(stdin)" ? Dir.pwd : File.dirname(asker))
    end

    def build(name, width, height, origin, fps, tile, own_scale, meta, painter = Painter, limit = 1024, &block)
      claim(name)
      check_scale(own_scale) if own_scale
      check_meta(meta)
      w = size(width, limit)
      h = size(height, limit)
      ox, oy = origin || [w / 2, h / 2]
      origin = ints(ox, oy)
      frames = painter.new(self, name, w, h, fps: fps, tile: tile).paint_sprite(&block)
      frames.each_with_index do |f, i|
        note("#{site}: frame #{i} of #{name.inspect} is empty") if f.canvas.empty?
      end
      @sprites[name] = Sprite.new(name: name, width: w, height: h, origin: origin, frames: frames, tile: tile,
                                   vector: painter == VectorPainter,
                                   px_per_unit: own_scale, meta: meta.transform_keys(&:to_s))
    end

    # Without chars:, whatever the font has of plain ASCII.
    def sheet_chars(font, face, chars)
      list = (chars || (" ".."~")).then { _1.is_a?(Range) ? _1.to_a : _1.to_s.chars }.uniq
      lacks = face.is_a?(Symbol) ? list.reject { Font.glyph(_1, face) } : face.missing(list.join)
      return list - lacks unless chars

      fail!("font_sheet: chars must be a string or a range of single characters") if list.empty? || list.any? { !_1.is_a?(String) || _1.size != 1 || _1.match?(/[[:cntrl:]]/) }
      fail!("font_sheet: font #{font.inspect} has no #{lacks.map(&:inspect).join(' ')}") if lacks.any?
      list
    end

    # Overflow is reported per canvas size, and here every letter has its own. Say it once instead.
    def spilled(name)
      vector, @overflows = @overflows.partition { |key, _| key[0] == name }.map(&:to_h)
      pixel, @clips = @clips.partition { |key, _| key[0] == name }.map(&:to_h)
      return "drawing goes #{vector.values.flat_map(&:values).max.ceil} px past" if vector.any?

      "drawing puts #{pixel.values.sum { _1[:clipped] }} px outside" if pixel.any?
    end

    def check_scale(number)
      nice = number.is_a?(Integer) || (number.is_a?(Float) && number.finite?)
      return number if nice && number.positive?

      fail!("px_per_unit must be a number above 0, got #{number.inspect}")
    end

    def check_meta(meta)
      fail!("meta must be a hash like { axles: 4 }, got #{meta.inspect}") unless meta.is_a?(Hash)
      meta.each do |key, value|
        fail!("meta keys must be symbols or strings, got #{key.inspect}") unless key.is_a?(Symbol) || key.is_a?(String)
        ok = [String, Integer, TrueClass, FalseClass].any? { value.is_a?(_1) } || (value.is_a?(Float) && value.finite?)
        fail!("meta #{key}: values must be numbers, strings or true/false, got #{value.inspect}") unless ok
      end
    end

    # Names become file names.
    def claim(name)
      fail!("name must be a symbol like :red_slime, got #{name.inspect}") unless name.is_a?(Symbol) && name.match?(/\A\w+\z/)
      fail!("#{name.inspect} is already defined") if sprites.key?(name) || sheets.key?(name)
    end

    def unknown(name, *, **)
      known = self.class.verbs.keys
      hint = [Painter, VectorPainter].any? { _1.word?(name) } ? " `#{name}` only works inside a sprite, tile, vector or part block." : ""
      fail!("unknown verb or variable `#{name}`.#{hint}#{Eggtempera.suggest(name, known)} Top-level verbs: #{known.join(' ')}")
    end

  end
end
