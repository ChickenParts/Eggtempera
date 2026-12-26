# frozen_string_literal: true

module Eggtempera
  # `self` inside a vector block. Same vocabulary as Painter where it makes sense,
  # but coordinates are fractional and everything becomes SVG.
  class VectorPainter < Drawing
    VALUES = (superclass::VALUES + %i[linear radial polar text_width]).freeze
    SIDES = Painter::SIDES
    BLENDS = %i[normal multiply screen overlay soft_light].freeze
    WHOLE = { cx: 0.5, cy: 0.5, r: 0.5 }.freeze

    def initialize(...)
      super
      start_layer(@canvas)
    end

    # --- shapes ---

    verb "rect x, y, w, h, color, radius: 0, outline: nil, width: 2",
         def rect(x, y, w, h, color, radius: 0, outline: nil, width: 2)
           nums(x, y, radius)
           w, h = positive(w, h)
           shape(:rect, { x: x, y: y, width: w, height: h, rx: radius.zero? ? nil : [radius, w / 2.0, h / 2.0].min },
                 [[x, y], [x + w, y], [x + w, y + h], [x, y + h]], color, outline, width)
         end

    verb "ellipse x, y, w, h, color, outline: nil, width: 2", def ellipse(x, y, w, h, color, outline: nil, width: 2)
      nums(x, y)
      w, h = positive(w, h)
      oval(x + w / 2.0, y + h / 2.0, w / 2.0, h / 2.0, color, outline, width)
    end

    verb "circle cx, cy, r, color, outline: nil, width: 2", def circle(cx, cy, r, color, outline: nil, width: 2)
      nums(cx, cy)
      positive(r)
      oval(cx, cy, r, r, color, outline, width)
    end

    verb "polygon [[x, y], ...], color, radius: 0, outline: nil, width: 2",
         def polygon(points, color, radius: 0, outline: nil, width: 2)
           points = pairs(points, 3)
           nums(radius)
           shape(:path, { d: radius.positive? ? rounded(points, radius) : "#{straight(points)}Z" }, points, color, outline, width)
         end

    verb "blob [[x, y], ...], color, outline: nil, width: 2", def blob(points, color, outline: nil, width: 2)
      d, trace = spline(pairs(points, 3), closed: true)
      shape(:path, { d: d }, trace, color, outline, width)
    end

    verb "star cx, cy, r, color, points: 5, inner: 0.5, radius: 0, outline: nil, width: 2",
         def star(cx, cy, r, color, points: 5, inner: 0.5, radius: 0, outline: nil, width: 2)
           nums(cx, cy, radius)
           positive(r)
           fail!("star: points must be a whole number 2..100, got #{points.inspect}") unless points.is_a?(Integer) && points.between?(2, 100)
           unit(inner)
           tips = Array.new(points * 2) { |i| polar(cx, cy, i.even? ? r : r * inner, i * 180.0 / points) }
           shape(:path, { d: radius.positive? ? rounded(tips, radius) : "#{straight(tips)}Z" }, tips, color, outline, width)
         end

    verb "path \"M0 0 C...\", color, outline: nil, width: 2", def path(data, color, outline: nil, width: 2)
      trace = begin
        Path.trace(data.to_s)
      rescue ArgumentError => e
        fail!("path: bad path data: #{e.message}")
      end
      shape(:path, { d: data.to_s }, trace, color, outline, width)
    end

    # --- strokes ---

    verb "line x1, y1, x2, y2, color, width: 2", def line(x1, y1, x2, y2, color, width: 2)
      nums(x1, y1, x2, y2)
      stroke(straight([[x1, y1], [x2, y2]]), [[x1, y1], [x2, y2]], color, width)
    end

    verb "polyline [[x, y], ...], color, width: 2", def polyline(points, color, width: 2)
      points = pairs(points, 2)
      stroke(straight(points), points, color, width)
    end

    verb "curve [[x, y], ...], color, width: 2", def curve(points, color, width: 2)
      stroke(*spline(pairs(points, 2), closed: false), color, width)
    end

    verb "arc cx, cy, r, from, to, color, width: 2", def arc(cx, cy, r, from, to, color, width: 2)
      nums(cx, cy, from, to)
      positive(r)
      turn = (to - from).clamp(-360, 360)
      steps = [(turn.abs / 90.0).ceil, 1].max
      each = turn.fdiv(steps)
      stops = (0..steps).map { polar(cx, cy, r, from + _1 * each) }
      d = "M#{xy(*stops[0])}" + stops.drop(1).map { "A#{xy(r, r)} 0 0 #{turn.positive? ? 1 : 0} #{xy(*_1)}" }.join
      stroke(d, (0..24).map { polar(cx, cy, r, from + turn * _1 / 24.0) }, color, width)
    end

    verb "text x, y, string, color, size: 32, font: \"sans-serif\", align: :left, bold: false",
         def text(x, y, string, color, size: 32, font: "sans-serif", align: :left, bold: false)
           nums(x, y)
           positive(size)
           choose(align, %i[left center right])
           return letters(x, y, string, color, size, font, align, bold) if font.is_a?(Symbol)

           fail!("text: for the font you loaded, write font: #{font.to_sym.inspect}") if script.fonts.key?(font.to_s.to_sym)
           anchor = { left: "start", center: "middle", right: "end" }[align]
           string.to_s.lines(chomp: true).each_with_index do |row, i|
             add(:text, { x: x, y: y + i * size * 1.2, "font-size": size, "font-family": font, "text-anchor": anchor,
                          "font-weight": bold ? "bold" : nil }, fill: paint(color), text: row)
           end
         end

    # --- gradients, usable where a shape takes a color ---

    def linear(*colors, dir: :down)
      fail!("linear: expected one of :down :up :left :right or degrees, got #{dir.inspect}") unless dir.is_a?(Numeric) || %i[down up left right].include?(dir)
      degrees = { right: 0, down: 90, left: 180, up: 270 }.fetch(dir) { dir }
      dx, dy = [Math.cos(degrees * Math::PI / 180), Math.sin(degrees * Math::PI / 180)].map { (_1 / 2).round(6) }
      Gradient.new(:linearGradient, { x1: 0.5 - dx, y1: 0.5 - dy, x2: 0.5 + dx, y2: 0.5 + dy }, stops(colors))
    end

    def radial(*colors, at: [0.5, 0.5], r: nil)
      cx, cy = pairs([at], 1).first
      Gradient.new(:radialGradient, WHOLE.merge(cx: cx, cy: cy, r: r || [cx, cy, 1 - cx, 1 - cy].max), stops(colors))
    end

    # --- whole-layer passes ---

    verb "outline color, width: 4", def outline(color, width: 4)
      positive(width)
      copies = silhouette(solid(color), width)
      expect(copies.any?, "found nothing drawn in this layer yet, so put it after the shapes")
      behind(Group.new(copies, role: :outline))
    end

    verb "shadow color, dx: 0, dy: 8, blur: 8, spread: 0", def shadow(color, dx: 0, dy: 8, blur: 8, spread: 0)
      nums(dx, dy, blur, spread)
      fail!("shadow: blur and spread must be 0 or more") if blur.negative? || spread.negative?
      rgba = solid(color)
      copies = silhouette(rgba | 255, spread)
      expect(copies.any?, "found nothing drawn in this layer yet, so put it after the shapes")
      behind(Group.new(copies, role: :shadow, matrix: Matrix.translate(dx, dy), blur: blur, opacity: (rgba & 255) / 255.0))
    end

    verb "rim side, color, width: 8, soft: 0", def rim(side, color, width: 8, soft: 0)
      dx, dy = SIDES[choose(side, SIDES.keys)]
      positive(width)
      nums(soft)
      shapes = filled
      expect(shapes.any?, "found no filled shapes in this layer")
      return if shapes.empty?

      shift = Matrix.multiply(Matrix.multiply(back, Matrix.translate(-dx * width, -dy * width)), @local)
      cover = Leaf.new(tag: :rect, attrs: { x: -@width, y: -@height, width: @width * 3, height: @height * 3 },
                       fill: solid(color), bleed: true, everywhere: true)
      shade = Group.new([Group.new([cover], matrix: Matrix.invert(Matrix.multiply(@base, @local)))], role: :shade, clip: shapes,
                                                            cut: shapes.map { |l, m| [l, Matrix.multiply(shift, m)] }, soft: soft)
      @canvas.children << shade
    end

    verb "grain color, size: 8, amount: 0.5, contrast: 4, seed: 0", def grain(color, size: 8, amount: 0.5, contrast: 4, seed: 0)
      across, down = size.is_a?(Array) ? pairs([size], 1).first : [size, size]
      positive(across, down, contrast)
      unit(amount)
      int(seed)
      paint = solid(color)
      shapes = filled
      expect(shapes.any?, "found no filled shapes in this layer")
      return if shapes.empty?

      # A tile's texture must line up with its edges, so there it ignores the layer's own placement.
      space = back
      space = Matrix.multiply(space, Matrix.invert(@base)) if @tile
      boxes = shapes.map { |l, m| Group.box(l, Matrix.multiply(Matrix.invert(space), m)) }
      box = if @tile || boxes.include?(nil) then [0, 0, @width, @height]
            else boxes.transpose.each_with_index.map { |v, i| i < 2 ? v.min.floor : v.max.ceil }
            end
      cover = Leaf.new(tag: :rect, attrs: { x: box[0], y: box[1], width: box[2] - box[0], height: box[3] - box[1] },
                       fill: paint, bleed: true, everywhere: true)
      texture = Grain.new(across, down, amount, contrast, seed, @tile ? 0 : nil)
      @canvas.children << Group.new([Group.new([cover], matrix: space, grain: texture)], role: :shade, clip: shapes)
    end

    # --- blocks ---

    verb "at(dx, dy) { ... }", def at(dx, dy, &block)
      nums(dx, dy)
      within(Matrix.translate(dx, dy), &block)
    end

    verb "rotate(degrees, about: [w/2, h/2]) { ... }", def rotate(degrees, about: middle, &block)
      nums(degrees)
      within(Matrix.about(*pairs([about], 1).first, Matrix.rotate(degrees)), &block)
    end

    verb "scale(sx, sy = sx, about: [w/2, h/2]) { ... }", def scale(sx, sy = sx, about: middle, &block)
      nums(sx, sy)
      fail!("scale: factors must not be 0") if sx.zero? || sy.zero?
      within(Matrix.about(*pairs([about], 1).first, [sx, 0, 0, sy, 0, 0]), &block)
    end

    verb "mirror(axis = :x, about: nil) { ... }", def mirror(axis = :x, about: nil, &block)
      choose(axis, %i[x y both])
      cx, cy = middle
      case axis
      when :x then cx = about || cx
      when :y then cy = about || cy
      else cx, cy = about || [cx, cy]
      end
      nums(cx, cy)
      layer = @layer
      before = layer.children.dup
      once = within(Matrix::IDENTITY, &block)
      flips = { x: [[-1, 1]], y: [[1, -1]], both: [[-1, 1], [1, -1], [-1, -1]] }[axis]
      # outline and shadow land in the layer, outside this block, so reflect them too.
      passes = layer.children.select { |c| c.is_a?(Group) && %i[outline shadow].include?(c.role) && before.none? { _1.equal?(c) } }
      flips.each do |sx, sy|
        m = Matrix.about(cx, cy, [sx, 0, 0, sy, 0, 0])
        @canvas.children << Group.new([once], matrix: m)
        across = Matrix.multiply(Matrix.multiply(@local, m), back)
        layer.children.unshift(*passes.map { |c| Group.new([c], matrix: across, role: c.role) })
      end
    end

    verb "layer(opacity: 1.0, blur: 0, blend: :normal) { ... }", def layer(opacity: 1.0, blur: 0, blend: :normal, &block)
      unit(opacity)
      choose(blend, BLENDS)
      nums(blur)
      saved = [@canvas, @layer, @local, @base]
      base = Matrix.multiply(@base, @local)
      group = Group.new(opacity: opacity == 1 ? nil : opacity, blur: blur, blend: blend == :normal ? nil : blend)
      @canvas.children << group
      @canvas = group
      start_layer(group, base)
      stage.instance_exec(&block)
    ensure
      @canvas, @layer, @local, @base = saved if saved
    end

    verb "inside(*colors) { ... }", def inside(*colors, &block)
      wanted = colors.map { solid(_1) }
      shapes = filled.select { |l,| wanted.empty? || wanted.include?(l.fill) }
      expect(shapes.any?, "found no #{colors.empty? ? 'filled' : colors.map(&:inspect).join(' or ')} shapes in this layer, so its block draws nothing")
      return if shapes.empty?

      group(Group.new(role: :shade, clip: shapes), &block)
    end

    verb "stamp name, x, y, frame: 0, scale: 1, rotate: 0, flip: nil, recolor: {}",
         def stamp(name, x, y, frame: 0, scale: 1, rotate: 0, flip: nil, recolor: {})
           nums(x, y, rotate)
           positive(scale)
           choose(flip, [nil, :x, :y, :both])
           source = script.find_sprite(name) { |message| fail!("stamp: #{message}") }
           fail!("stamp: #{name.inspect} is a pixel drawing and cannot go in a vector one") unless source.vector
           shot = source.frames[int(frame) % source.frames.size].canvas
           shot = shot.recolor(swaps(recolor)) unless recolor.empty?
           # Report overflow at the stamp, not inside the original.
           here = "#{trace}: stamp"
           shot = shot.each_leaf_copy { |l| l.site = here; l.bleed ||= @bleed }
           # x, y is the top left corner of the unrotated stamp.
           cx = source.width * scale / 2.0
           cy = source.height * scale / 2.0
           m = Matrix.multiply(Matrix.translate(x + cx, y + cy), Matrix.rotate(rotate))
           m = Matrix.multiply(m, [%i[x both].include?(flip) ? -scale : scale, 0, 0, %i[y both].include?(flip) ? -scale : scale, 0, 0])
           @canvas.children << Group.new([shot], matrix: Matrix.multiply(m, Matrix.translate(-source.width / 2.0, -source.height / 2.0)))
         end

    # --- helpers that return values ---

    # Smooth loop over t in 0..1: 0 -> amount -> 0 -> -amount -> 0.
    def wave(t, amount = 1, phase: 0) = (Math.sin((t + phase) * 2 * Math::PI) * amount).round(6)

    # [x, y] at an angle: 0 is up, 90 is right.
    def polar(cx, cy, r, degrees)
      a = degrees * Math::PI / 180
      [(cx + r * Math.sin(a)).round(6), (cy - r * Math.cos(a)).round(6)]
    end

    # Width of text in a font from `font`, for sizing things to fit it. The longest line counts.
    def text_width(string, size: 32, font: nil)
      fail!("text_width: size must be a number above 0, got #{size.inspect}") unless size.is_a?(Numeric) && size.positive?
      rows(string, font, "text_width").map { _1.width * size.fdiv(Typeface::EM) }.max.to_f.round(3)
    end

    private

    def blank = Group.new

    def add_frames(...)
      super
    ensure
      start_layer(@canvas)
    end

    def begin_frame = start_layer(@canvas)

    # Shapes poking out of the canvas, one report per line and part call.
    def end_frame
      return @canvas = @canvas.wrapped(@width, @height, Matrix::IDENTITY, @canvas.reach + 1) if @tile

      @canvas.leaves([:shade]).each do |leaf, m|
        next if leaf.bleed || !(box = Group.box(leaf, m))

        over = { left: -box[0], top: -box[1], right: box[2] - @width, bottom: box[3] - @height }.select { |_, v| v > 0.5 }
        next if over.empty?

        script.overflow(@name, leaf.site, over, @width, @height)
      end
    end

    # --- tree building ---

    # base places the layer on the canvas; local is the transform within the layer.
    def start_layer(group, base = Matrix::IDENTITY)
      @layer = group
      @base = base
      @local = Matrix::IDENTITY
    end

    # The canvas center in the current coordinates.
    def middle = Matrix.apply(Matrix.invert(Matrix.multiply(@base, @local)), @width / 2.0, @height / 2.0)
    def back = Matrix.invert(@local)

    def within(matrix, &block) = group(Group.new(matrix: matrix), &block)

    def group(node, &block)
      outer = [@canvas, @local]
      @canvas.children << node
      @canvas = node
      @local = Matrix.multiply(@local, node.matrix)
      stage.instance_exec(&block)
      node
    ensure
      @canvas, @local = outer
    end

    # The layer's filled shapes, placed in the current coordinates.
    def filled
      @layer.leaves(%i[shade outline shadow]).select { |l,| l.fill }.map { |l, m| [l, Matrix.multiply(back, m)] }
    end

    # Flat copies of everything in the layer, grown by `grow` on each side.
    def silhouette(rgba, grow)
      @layer.leaves(%i[shade shadow]).map do |l, m|
        # A lopsided scale would stretch the grown edge, so apply it to the shape first.
        l, m = bake(l, m), Matrix::IDENTITY unless Matrix.even?(m) || l.text
        width = (l.stroke ? l.width : 0) + 2 * grow / Matrix.zoom(m)
        copy = l.dup
        copy.fill = l.fill && rgba
        copy.stroke = width.positive? ? rgba : nil
        copy.width = width
        copy.site = "#{trace}: #{calls.last.name}"
        copy.bleed = @bleed
        Group.new([copy], matrix: m)
      end
    end

    # The same shape as a path with the matrix already applied.
    def bake(leaf, m)
      a = leaf.attrs
      data = case leaf.tag
             when :ellipse then rounded_box(a[:cx] - a[:rx], a[:cy] - a[:ry], a[:rx] * 2, a[:ry] * 2, a[:rx], a[:ry])
             when :rect then rounded_box(a[:x], a[:y], a[:width], a[:height], a[:rx] || 0, a[:rx] || 0)
             else a[:d]
             end
      # Absolute straight and bezier segments map point by point; anything else uses the traced points.
      data = straight(leaf.points) + (leaf.fill ? "Z" : "") if data.match?(/[^MLQCZ\d\s.,+-]/)
      leaf.dup.tap do |l|
        l.tag = :path
        l.attrs = { d: moved(data, m) }
        l.width = leaf.width * Matrix.zoom(m)
        l.points = leaf.points.map { Matrix.apply(m, *_1) }
      end
    end

    # Path data made only of points (M L C Q Z), with a matrix applied.
    def moved(data, m) = data.gsub(Typeface::PAIR) { "#{xy(*Matrix.apply(m, $1.to_f, $2.to_f))} " }

    def rounded_box(x, y, w, h, rx, ry)
      ex = rx * 0.447715
      ey = ry * 0.447715
      r = x + w
      b = y + h
      "M#{xy(x + rx, y)}L#{xy(r - rx, y)}C#{xy(r - ex, y)} #{xy(r, y + ey)} #{xy(r, y + ry)}" \
        "L#{xy(r, b - ry)}C#{xy(r, b - ey)} #{xy(r - ex, b)} #{xy(r - rx, b)}" \
        "L#{xy(x + rx, b)}C#{xy(x + ex, b)} #{xy(x, b - ey)} #{xy(x, b - ry)}" \
        "L#{xy(x, y + ry)}C#{xy(x, y + ey)} #{xy(x + ex, y)} #{xy(x + rx, y)}Z"
    end

    def behind(group) = @layer.children.unshift(group)

    def add(tag, attrs, fill: nil, stroke: nil, width: 0, points: nil, text: nil)
      @canvas.children << Leaf.new(tag: tag, attrs: attrs, fill: fill, stroke: stroke, width: width, points: points,
                                   text: text, site: "#{trace}: #{calls.last.name}", bleed: @bleed)
    end

    # Text as ordinary shapes.
    def letters(x, y, string, color, size, font, align, bold)
      fail!("text: bold: only works with installed fonts. Load the bold file as its own `font`") if bold
      zoom = size.fdiv(Typeface::EM)
      rows(string, font, "text").each_with_index do |row, i|
        next if row.points.empty?

        left = x - row.width * zoom * { left: 0, center: 0.5, right: 1 }[align]
        place = [zoom, 0, 0, zoom, left, y + i * size * 1.2]
        add(:path, { d: moved(row.data, place) }, fill: paint(color), points: row.points.map { Matrix.apply(place, *_1) })
      end
    end

    def rows(string, font, verb)
      face = script.fonts[font] || fail!("#{verb}: unknown font #{font.inspect}.#{Eggtempera.suggest(font, script.fonts.keys)} " \
                                         "Load it at the top of the script: font :title, \"title.ttf\"")
      string = string.to_s.encode("UTF-8")
      lacks = face.missing(string)
      fail!("#{verb}: font #{font.inspect} has no #{lacks.map(&:inspect).join(' ')}") if lacks.any?
      string.lines(chomp: true).map { face.row(_1) }
    rescue EncodingError, ArgumentError
      fail!("#{verb}: the string is not valid text")
    rescue Error => e
      e.site ? raise : fail!("#{verb}: #{e.message}")
    end

    def shape(tag, attrs, points, color, border, width)
      fail!("#{calls.last.name}: needs a color or an outline:") unless color || border
      positive(width)
      add(tag, attrs, fill: color && paint(color), stroke: border && paint(border), width: width, points: points)
    end

    def stroke(data, points, color, width)
      positive(width)
      add(:path, { d: data }, stroke: paint(color), width: width, points: points)
    end

    def oval(cx, cy, rx, ry, *style)
      around = Array.new(48) { |i| a = i * Math::PI / 24; [cx + rx * Math.cos(a), cy + ry * Math.sin(a)] }
      shape(:ellipse, { cx: cx, cy: cy, rx: rx, ry: ry }, around, *style)
    end

    # --- arguments ---

    def nums(*values)
      bad = values.find { |v| !(v.is_a?(Integer) || (v.is_a?(Numeric) && v.real? && v.finite?)) }
      fail!("#{calls.last&.name}: expected a number, got #{bad.inspect}#{usage}") if values.include?(nil) || bad
      values
    end

    def positive(*values)
      nums(*values)
      bad = values.find { !_1.positive? }
      fail!("#{calls.last.name}: sizes must be more than 0, got #{bad}") if bad
      values
    end

    def pairs(points, min)
      ok = points.is_a?(Array) && points.size >= min && points.all? { _1.is_a?(Array) && _1.size == 2 }
      fail!("#{calls.last&.name}: needs #{min == 1 ? 'an [x, y] pair' : "an array of at least #{min} [x, y] pairs"}") unless ok
      points.each { nums(*_1) }
    end

    def paint(color) = color.is_a?(Gradient) ? color : solid(color)

    def solid(color)
      fail!("#{calls.last.name}: takes a plain color here, not a gradient") if color.is_a?(Gradient)
      value = rgba(color)
      fail!("#{calls.last.name}: vector drawings cannot erase with :clear. Limit drawing with `inside`, or change the order") if value.zero?
      value
    end

    def stops(colors)
      colors = colors.first if colors.first.is_a?(Array)
      fail!("gradients need 2 or more colors") if colors.size < 2
      # Transparent stops are fine here.
      colors.map { rgba(_1) }
    end

    # --- path data ---

    def xy(x, y) = "#{SVG.number(x)} #{SVG.number(y)}"
    def straight(points) = "M#{points.map { xy(*_1) }.join('L')}"

    # Corners cut back by up to `radius` and joined with a curve.
    def rounded(points, radius)
      n = points.size
      parts = points.each_index.map do |i|
        x, y = points[i]
        near = [points[i - 1], points[(i + 1) % n]].map do |px, py|
          length = Math.hypot(px - x, py - y)
          t = length.zero? ? 0 : [radius / length, 0.5].min
          [x + (px - x) * t, y + (py - y) * t]
        end
        "#{xy(*near[0])}Q#{xy(x, y)} #{xy(*near[1])}"
      end
      "M#{parts.join('L')}Z"
    end

    # Catmull-Rom through every point, as beziers. Returns [path data, traced points].
    def spline(points, closed:)
      n = points.size
      pick = ->(i) { closed ? points[i % n] : points[i.clamp(0, n - 1)] }
      trace = [points.first]
      curves = Array.new(closed ? n : n - 1) do |i|
        a, b, c, d = [i - 1, i, i + 1, i + 2].map(&pick)
        p1 = [b[0] + (c[0] - a[0]) / 6.0, b[1] + (c[1] - a[1]) / 6.0]
        p2 = [c[0] - (d[0] - b[0]) / 6.0, c[1] - (d[1] - b[1]) / 6.0]
        trace.concat(Path.bezier([b, p1, p2, c], 8))
        "C#{xy(*p1)} #{xy(*p2)} #{xy(*c)}"
      end
      ["M#{xy(*points.first)}#{curves.join}#{'Z' if closed}", trace]
    end
  end
end
