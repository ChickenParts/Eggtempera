# frozen_string_literal: true

module Eggtempera
  # `self` inside a sprite block. Every public verb here is part of the DSL.
  class Painter < Drawing
    VALUES = (superclass::VALUES + %i[text_width]).freeze
    BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { (_1 + 0.5) / 16 }.freeze
    SIDES = {
      top: [0, -1], bottom: [0, 1], left: [-1, 0], right: [1, 0],
      top_left: [-1, -1], top_right: [1, -1], bottom_left: [-1, 1], bottom_right: [1, 1]
    }.freeze
    NEAR = [[0, -1], [-1, 0], [1, 0], [0, 1]].freeze
    DIAGONAL = [[-1, -1], [1, -1], [-1, 1], [1, 1]].freeze

    def initialize(...)
      super
      @transforms = []
      @mask = nil
    end

    # --- shapes ---

    verb "pixel x, y, color", def pixel(x, y, color)
      paint([ints(x, y)], rgba(color))
    end

    verb "line x1, y1, x2, y2, color, width: 1", def line(x1, y1, x2, y2, color, width: 1)
      paint(thicken(segment(*ints(x1, y1, x2, y2)), size(width)), rgba(color))
    end

    verb "polyline [[x, y], ...], color, width: 1", def polyline(points, color, width: 1)
      path = vertices(points, 2).each_cons(2).flat_map { |a, b| segment(*a, *b) }
      paint(thicken(path, size(width)), rgba(color))
    end

    verb "rect x, y, w, h, color, outline: nil, radius: 0", def rect(x, y, w, h, color, outline: nil, radius: 0)
      x, y = ints(x, y)
      w = size(w)
      h = size(h)
      r = int(radius).clamp(0, [w, h].min / 2)
      points = grid(x, y, w, h)
      points = points.select { |px, py| in_rounded?(px - x, py - y, w, h, r) } if r.positive?
      shape(points, color, outline)
    end

    verb "ellipse x, y, w, h, color, outline: nil", def ellipse(x, y, w, h, color, outline: nil)
      shape(ellipse_points(*ints(x, y), size(w), size(h)), color, outline)
    end

    verb "circle cx, cy, r, color, outline: nil", def circle(cx, cy, r, color, outline: nil)
      ints(cx, cy, r)
      d = size(2 * r + 1)
      shape(ellipse_points(int(cx - r), int(cy - r), d, d), color, outline)
    end

    verb "polygon [[x, y], ...], color, outline: nil", def polygon(points, color, outline: nil)
      shape(polygon_points(vertices(points, 3)), color, outline)
    end

    verb "art x, y, text, \"#\" => color, ...", def art(x, y, text, **key)
      x, y = ints(x, y)
      colors = key.to_h { |char, color| [char.to_s, rgba(color)] }
      points = text.lines(chomp: true).each_with_index.flat_map do |line, row|
        line.each_char.with_index.filter_map do |char, col|
          next if [".", " "].include?(char) && !colors.key?(char)

          color = colors[char] || fail!("art: character #{char.inspect} at row #{row}, column #{col} has no color. " \
            "Key has: #{colors.keys.join(' ')} (\".\" and space are transparent)")
          [x + col, y + row, color]
        end
      end
      paint(points)
    end

    verb "text x, y, string, color, scale: 1, font: :small", def text(x, y, string, color, scale: 1, font: :small)
      check_font(font)
      x, y = ints(x, y)
      s = size(scale, 64)
      points = Font.points(string.to_s, font) do |char|
        hint = " font: :big has it." if Font.glyph(char, :big)
        fail!("text: no glyph for #{char.inspect}.#{hint} Available: #{(font == :big ? Font::BIG : Font::GLYPHS).keys.join}")
      end
      paint(points.flat_map { |px, py| grid(x + px * s, y + py * s, s, s) }, rgba(color))
    end

    # --- texture ---

    verb "dither x, y, w, h, color, amount: 0.5", def dither(x, y, w, h, color, amount: 0.5)
      unit(amount)
      points = grid(*ints(x, y), size(w), size(h)).select { |px, py| bayer(px, py) < amount }
      paint(points, rgba(color))
    end

    verb "gradient x, y, w, h, [color, ...], dir: :down, dither: true",
         def gradient(x, y, w, h, colors, dir: :down, dither: true)
           x, y = ints(x, y)
           w = size(w)
           h = size(h)
           choose(dir, %i[down up left right])
           fail!("gradient: needs an array of 2 or more colors") unless colors.is_a?(Array) && colors.size > 1
           steps = colors.map { rgba(_1) }
           paint(grid(x, y, w, h).map do |px, py|
             t = { down: (py - y + 0.5) / h, right: (px - x + 0.5) / w }
             t = t[dir] || 1 - t[dir == :up ? :down : :right]
             band = dither ? (t * (steps.size - 1) + 1 - bayer(px, py)).floor : (t * steps.size).floor
             [px, py, steps[band.clamp(0, steps.size - 1)]]
           end)
         end

    verb "noise x, y, w, h, color, amount: 0.1, seed: 0", def noise(x, y, w, h, color, amount: 0.1, seed: 0)
      unit(amount)
      rng = Random.new(int(seed))
      paint(grid(*ints(x, y), size(w), size(h)).select { rng.rand < amount }, rgba(color))
    end

    # --- whole-layer passes ---

    verb "flood x, y, color", def flood(x, y, color)
      color = rgba(color)
      transform([ints(x, y)]).each do |start|
        start = wrap(*start)
        next write([start], color) unless @canvas.inside?(*start)

        target = @canvas[*start]
        seen = { start => true }
        queue = [start]
        while (cx, cy = queue.shift)
          NEAR.each do |dx, dy|
            spot = wrap(cx + dx, cy + dy)
            next if seen[spot] || !@canvas.inside?(*spot) || @canvas[*spot] != target

            seen[spot] = true
            queue << spot
          end
        end
        write(seen.keys, color)
      end
    end

    verb "outline color, corners: false", def outline(color, corners: false)
      near = corners ? NEAR + DIAGONAL : NEAR
      spots = opaque.flat_map { |x, y| near.map { |dx, dy| wrap(x + dx, y + dy) } }.uniq
      write(spots.select { |x, y| @canvas[x, y].zero? }, rgba(color))
    end

    verb "rim side, color, width: 1", def rim(side, color, width: 1)
      dx, dy = SIDES[choose(side, SIDES.keys)]
      reach = 1..size(width)
      points = opaque.select { |x, y| reach.any? { |n| @canvas[*wrap(x + dx * n, y + dy * n)].zero? } }
      write(points, rgba(color))
      hit = points.any? { |x, y| @mask.nil? || @mask[y * @width + x] }
      expect(hit, "found no #{side} edge to shade. It follows the edge of the whole layer, so put the shape in its own `layer { }`")
    end

    verb "recolor from => to, ...", def recolor(**map)
      map.each_key { |from| expect(@canvas.px.include?(rgba(from)), "found no #{from.inspect} pixels in this layer") }
      map = map.to_h { |from, to| [rgba(from), rgba(to)] }
      @canvas.px.map! { map.fetch(_1, _1) }
    end

    # --- blocks ---

    verb "at(dx, dy) { ... }", def at(dx, dy, &block)
      transformed([:at, *ints(dx, dy)], &block)
    end

    verb "mirror(axis = :x, about: nil) { ... }", def mirror(axis = :x, about: nil, &block)
      choose(axis, %i[x y both])
      offsets = @transforms.select { _1.first == :at }
      cx = @width / 2.0 - offsets.sum { _1[1] }
      cy = @height / 2.0 - offsets.sum { _1[2] }
      case axis
      when :x then cx = about || cx
      when :y then cy = about || cy
      else cx, cy = about || [cx, cy]
      end
      transformed([:mirror, axis, int(cx * 2 - 1), int(cy * 2 - 1)], &block)
    end

    verb "layer(opacity: 1.0) { ... }", def layer(opacity: 1.0, &block)
      unit(opacity)
      below = @canvas
      @canvas = blank
      begin
        stage.instance_exec(&block)
        top = @canvas
      ensure
        @canvas = below
      end
      points = []
      top.each { |x, y, c| points << [x, y, Color.fade(c, opacity)] unless c.zero? }
      write(points.reject { _1[2].zero? })
    end

    verb "inside(*colors) { ... }", def inside(*colors, &block)
      wanted = colors.map { rgba(_1) }
      outer = @mask
      @mask = @canvas.px.each_with_index.map do |c, i|
        (wanted.empty? ? !c.zero? : wanted.include?(c)) && (outer.nil? || outer[i])
      end
      expect(@mask.any?, "found no #{colors.empty? ? 'drawn' : colors.map(&:inspect).join(' or ')} pixels in this layer, so its block draws nothing")
      stage.instance_exec(&block)
    ensure
      @mask = outer
    end

    verb "stamp name, x, y, frame: 0, flip: nil, rotate: 0, recolor: {}",
         def stamp(name, x, y, frame: 0, flip: nil, rotate: 0, recolor: {})
           x, y = ints(x, y)
           choose(flip, [nil, :x, :y, :both])
           choose(rotate, [0, 90, 180, 270])
           source = script.find_sprite(name) { |message| fail!("stamp: #{message}") }
           fail!("stamp: #{name.inspect} is a vector drawing and cannot go in a pixel one") if source.vector
           shot = source.frames[int(frame) % source.frames.size].canvas
           shot = shot.flip(flip) if flip
           shot = shot.rotate(rotate / 90)
           swap = swaps(recolor)
           points = []
           shot.each { |sx, sy, c| points << [x + sx, y + sy, swap.fetch(c, c)] unless c.zero? }
           paint(points)
         end

    # --- helpers that return values ---

    # Smooth loop over t in 0..1: 0 -> amount -> 0 -> -amount -> 0, rounded to pixels.
    def wave(t, amount = 1, phase: 0) = (Math.sin((t + phase) * 2 * Math::PI) * amount).round(6).round

    def text_width(string, scale: 1, font: :small)
      check_font(font)
      Font.width(string.to_s, font) * scale
    end

    private

    def check_font(font)
      return if Font::SIZES.key?(font)

      loaded = " Fonts loaded from files only work in vector drawings." if script.fonts.key?(font)
      fail!("text: font must be :small or :big here, got #{font.inspect}.#{loaded}")
    end

    def blank = Canvas.new(@width, @height)

    def finish_call(call)
      super
      script.clipped(@name, call, trace(call.site), @width, @height) if call.clipped.positive? && !@bleed
    end

    # --- pixel plumbing ---

    def transformed(step, &block)
      @transforms.push(step)
      stage.instance_exec(&block)
    ensure
      @transforms.pop
    end

    def transform(points)
      @transforms.reverse_each do |kind, a, b, c|
        points =
          if kind == :at then points.map { |x, y, *color| [x + a, y + b, *color] }
          else
            points.flat_map do |x, y, *color|
              out = [[x, y, *color]]
              out << [b - x, y, *color] unless a == :y
              out << [x, c - y, *color] unless a == :x
              out << [b - x, c - y, *color] if a == :both
              out
            end
          end
      end
      points
    end

    def paint(points, color = nil) = write(transform(points).uniq, color)

    # Write points already in canvas space. Color 0 erases.
    def write(points, color = nil)
      call = calls.last
      points.each do |x, y, own|
        c = color || own
        call.drawn += 1
        x, y = wrap(x, y)
        unless @canvas.inside?(x, y)
          call.clipped += 1 unless c.zero? # erasing off-canvas loses nothing
          next
        end

        i = y * @width + x
        next if @mask && !@mask[i]

        @canvas.px[i] = c.zero? ? 0 : Color.over(@canvas.px[i], c)
      end
    end

    def wrap(x, y) = @tile ? [x % @width, y % @height] : [x, y]

    def opaque
      points = []
      @canvas.each { |x, y, c| points << [x, y] unless c.zero? }
      points
    end

    # --- geometry ---

    def shape(points, color, border)
      paint(points, rgba(color)) if color
      return unless border

      set = points.to_h { [_1, true] }
      paint(points.reject { |x, y| NEAR.all? { |dx, dy| set[[x + dx, y + dy]] } }, rgba(border))
    end

    def grid(x, y, w, h) = (y...y + h).flat_map { |py| (x...x + w).map { |px| [px, py] } }

    def bayer(x, y) = BAYER[(y % 4) * 4 + x % 4]

    def vertices(points, min)
      ok = points.is_a?(Array) && points.size >= min && points.all? { _1.is_a?(Array) && _1.size == 2 }
      fail!("#{calls.last.name}: needs an array of at least #{min} [x, y] pairs") unless ok
      points.map { ints(*_1) }
    end

    def thicken(points, width)
      return points if width == 1

      off = (width - 1) / 2
      points.flat_map { |x, y| grid(x - off, y - off, width, width) }.uniq
    end

    def segment(x1, y1, x2, y2)
      dx = (x2 - x1).abs
      dy = -(y2 - y1).abs
      fail!("#{calls.last.name}: line is longer than 4096 px") if [dx, -dy].max > 4096
      sx = x1 < x2 ? 1 : -1
      sy = y1 < y2 ? 1 : -1
      err = dx + dy
      points = [[x1, y1]]
      until x1 == x2 && y1 == y2
        twice = 2 * err
        (err += dy; x1 += sx) if twice >= dy
        (err += dx; y1 += sy) if twice <= dx
        points << [x1, y1]
      end
      points
    end

    def ellipse_points(x, y, w, h)
      return grid(x, y, 3, 3) - [[x, y], [x + 2, y], [x, y + 2], [x + 2, y + 2]] if w == 3 && h == 3

      grid(x, y, w, h).select do |px, py|
        ((2 * (px - x) + 1 - w).fdiv(w)**2) + ((2 * (py - y) + 1 - h).fdiv(h)**2) <= 1
      end
    end

    def in_rounded?(x, y, w, h, r)
      dx = [r - x - 0.5, x + 0.5 - (w - r), 0].max
      dy = [r - y - 0.5, y + 0.5 - (h - r), 0].max
      # r = 1 drops just the corner pixel.
      r == 1 ? dx.zero? || dy.zero? : dx * dx + dy * dy <= r * r
    end

    # Even-odd fill plus the edges themselves, so vertices are always covered.
    def polygon_points(vs)
      edges = vs.zip(vs.rotate)
      points = edges.flat_map { |a, b| segment(*a, *b) }
      y1, y2 = vs.map(&:last).minmax
      (y1..y2).each do |y|
        crossings = edges.filter_map do |(ax, ay), (bx, by)|
          ax + (y - ay) * (bx - ax).fdiv(by - ay) if (ay <= y) != (by <= y)
        end
        crossings.sort.each_slice(2) { |a, b| (a.ceil..b.floor).each { |x| points << [x, y] } }
      end
      points.uniq
    end
  end
end
