# frozen_string_literal: true

require "cgi/escape"
require "open3"

module Eggtempera
  # 2D affine matrices as [a, b, c, d, e, f], the SVG order.
  module Matrix
    IDENTITY = [1, 0, 0, 1, 0, 0].freeze

    module_function

    def translate(x, y) = [1, 0, 0, 1, x, y]
    def about(cx, cy, m) = multiply(multiply(translate(cx, cy), m), translate(-cx, -cy))

    def rotate(degrees)
      r = degrees * Math::PI / 180
      [Math.cos(r), Math.sin(r), -Math.sin(r), Math.cos(r), 0, 0]
    end

    def multiply(m, n)
      a, b, c, d, e, f = m
      g, h, i, j, k, l = n
      [a * g + c * h, b * g + d * h, a * i + c * j, b * i + d * j, a * k + c * l + e, b * k + d * l + f]
    end

    def invert(m)
      a, b, c, d, e, f = m
      det = (a * d - b * c).to_f
      [d / det, -b / det, -c / det, a / det, (c * f - d * e) / det, (b * e - a * f) / det]
    end

    def apply(m, x, y) = [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]]
    # True when the matrix keeps circles round, so strokes scale evenly.
    def even?(m)
      a, b, c, d = m
      size = a * a + b * b
      (size - c * c - d * d).abs < 1e-6 * size && (a * c + b * d).abs < 1e-6 * size
    end

    def zoom(m) = Math.sqrt((m[0] * m[3] - m[1] * m[2]).abs)
  end

  # A gradient fill. Stops are 0xRRGGBBAA colors, evenly spaced.
  Gradient = Struct.new(:tag, :attrs, :stops)

  # Noise that turns a flat color into a texture. width and height are the size of its specks.
  # tile: nil, or how far a tile's texture must carry on past its edges, for blurs.
  Grain = Struct.new(:width, :height, :amount, :contrast, :seed, :tile)

  # One shape. `points` trace its edge (nil if unknown) and are used for bounds only.
  Leaf = Struct.new(:tag, :attrs, :fill, :stroke, :width, :points, :text, :site, :bleed, :everywhere, keyword_init: true)

  # role: nil for normal content, :outline / :shadow / :shade for passes, which
  # later passes treat differently. clip and cut are lists of [leaf, matrix].
  class Group
    attr_accessor :children, :matrix, :role, :opacity, :blur, :clip, :cut, :soft, :grain, :blend

    def initialize(children = [], matrix: Matrix::IDENTITY, **opts)
      @children = children
      @matrix = matrix
      opts.each { |k, v| public_send(:"#{k}=", v) }
    end

    # Frames append to a copy; finished children are shared.
    def copy = dup.tap { _1.children = children.dup }
    def empty? = leaves.empty?

    # [[leaf, matrix], ...] in this group's outer space, skipping the given roles.
    def leaves(skip = [], outer = Matrix::IDENTITY)
      m = Matrix.multiply(outer, matrix)
      children.flat_map do |c|
        next [[c, m]] if c.is_a?(Leaf)

        skip.include?(c.role) ? [] : c.leaves(skip, m)
      end
    end

    def recolor(swap)
      # A translucent use of a swapped color changes too, and stays as translucent.
      one = lambda do |c|
        swap.fetch(c) { (to = swap[c | 255]) ? Color.fade(to, (c & 255) / 255.0) : c }
      end
      tint = lambda do |paint|
        next paint && one[paint] unless paint.is_a?(Gradient)

        Gradient.new(paint.tag, paint.attrs, paint.stops.map(&one))
      end
      each_leaf_copy { |l| l.fill = tint[l.fill]; l.stroke = tint[l.stroke] }
    end

    # A deep copy with the block applied to every leaf.
    def each_leaf_copy(&change)
      dup.tap { |g| g.children = children.map { |c| c.is_a?(Group) ? c.each_leaf_copy(&change) : c.dup.tap(&change) } }
    end

    # A copy where every shape repeats each w x h step, as far as it shows inside
    # one cell. Shapes repeat one by one, not the finished picture, so a background
    # can't cover something hanging over from the next cell.
    def wrapped(w, h, outer = Matrix::IDENTITY, margin = 1)
      m = Matrix.multiply(outer, matrix)
      margin += 3 * (blur || 0) * Matrix.zoom(m)
      repeat = lambda do |leaf, own, reach|
        at = Matrix.multiply(m, own)
        Group.steps(Group.box(leaf, at), w, h, reach).map do |x, y|
          [leaf, x.zero? && y.zero? ? own : Matrix.multiply(Matrix.invert(m), Matrix.multiply(Matrix.translate(x * w, y * h), at))]
        end
      end
      dup.tap do |g|
        g.grain = grain&.dup&.tap { _1.tile = margin > 1 ? margin : 0 }
        g.clip = clip&.flat_map { |l, own| repeat[l, own, margin] }
        g.cut = cut&.flat_map { |l, own| repeat[l, own, margin + 3 * (soft || 0) * Matrix.zoom(m)] }
        g.children = children.flat_map do |c|
          next c.wrapped(w, h, m, margin) if c.is_a?(Group)
          next c if c.everywhere

          copy = c.dup.tap { _1.bleed = true }
          repeat[copy, Matrix::IDENTITY, margin].map { |l, own| own == Matrix::IDENTITY ? l : Group.new([l], matrix: own) }
        end
      end
    end

    # How far blurs inside can carry color, in outer units.
    def reach(outer = Matrix::IDENTITY)
      m = Matrix.multiply(outer, matrix)
      3 * ((blur || 0) + (cut && soft || 0)) * Matrix.zoom(m) + (children.grep(Group).map { _1.reach(m) }.max || 0)
    end

    # Which whole-cell steps bring a box into the cell at the origin.
    def self.steps(box, w, h, reach)
      return [-1, 0, 1].product([-1, 0, 1]) unless box

      x1, y1, x2, y2 = box
      across = ((-reach - x2).fdiv(w).ceil..(w + reach - x1).fdiv(w).floor)
      down = ((-reach - y2).fdiv(h).ceil..(h + reach - y1).fdiv(h).floor)
      down.flat_map { |y| across.map { |x| [x, y] } }
    end

    # How many shapes use each color.
    def colors
      leaves.flat_map { |l,| [l.fill, l.stroke].compact.flat_map { _1.is_a?(Gradient) ? _1.stops : [_1] }.uniq }.tally
    end

    def bounds
      boxes = leaves([:shade]).filter_map { |l, m| Group.box(l, m) }
      return if boxes.empty?

      x1, y1, x2, y2 = boxes.transpose.each_with_index.map { |v, i| i < 2 ? v.min.floor : v.max.ceil }
      [x1, y1, x2 - x1, y2 - y1]
    end

    # [left, top, right, bottom] of a transformed leaf including its stroke.
    def self.box(leaf, matrix)
      return if leaf.points.nil? || leaf.points.empty?

      xs, ys = leaf.points.map { Matrix.apply(matrix, *_1) }.transpose
      pad = leaf.stroke ? leaf.width * Matrix.zoom(matrix) / 2.0 : 0
      [xs.min - pad, ys.min - pad, xs.max + pad, ys.max + pad]
    end
  end

  # Serializes a Group tree. Definitions are numbered in order, so output is stable.
  class SVG
    def self.document(root, width, height) = new(width, height).document(root)

    def self.number(value) = value.is_a?(Integer) ? value.to_s : format("%.3f", value).sub(/\.?0+\z/, "").sub(/\A-0\z/, "0")

    def initialize(width, height)
      @width = width
      @height = height
      @defs = {}
    end

    def document(root)
      body = render(root, 1)
      defs = @defs.empty? ? "" : "  <defs>\n#{@defs.map { |xml, id| "    #{xml.sub(' ', " id=\"#{id}\" ")}\n" }.join}  </defs>\n"
      %(<svg xmlns="http://www.w3.org/2000/svg" width="#{@width}" height="#{@height}" viewBox="0 0 #{@width} #{@height}">\n) +
        "#{defs}#{body}</svg>\n"
    end

    private

    def define(xml) = @defs[xml] ||= "d#{@defs.size + 1}"

    def render(node, depth)
      pad = "  " * depth
      return "#{pad}#{leaf(node)}\n" if node.is_a?(Leaf)
      return "" if node.children.empty?

      attrs = { transform: transform(node.matrix), opacity: node.opacity && SVG.number(node.opacity) }
      attrs[:"clip-path"] = "url(##{clip(node.clip)})" if node.clip
      attrs[:mask] = "url(##{cut(node.cut, node.soft, node.clip)})" if node.cut
      attrs[:filter] = "url(##{blur(node.blur, node.children.flat_map { |c| c.is_a?(Leaf) ? [[c, Matrix::IDENTITY]] : c.leaves })})" if node.blur&.positive?
      return "#{pad}<g#{write(attrs)}>\n#{textured(node, depth + 1)}#{pad}</g>\n" if node.grain

      attrs[:style] = "mix-blend-mode:#{node.blend.to_s.tr('_', '-')}" if node.blend
      inner = node.children.map { render(_1, depth + 1) }.join
      "#{pad}<g#{write(attrs)}>\n#{inner}#{pad}</g>\n"
    end

    def write(attrs) = attrs.compact.map { |k, v| %( #{k}="#{CGI.escapeHTML(v.is_a?(Numeric) ? SVG.number(v) : v.to_s)}") }.join

    def transform(m)
      return if m == Matrix::IDENTITY

      # Keep more digits here: rounding a scale moves far-away points.
      "matrix(#{m.map { format('%.6f', _1).sub(/\.?0+\z/, '').sub(/\A-0\z/, '0') }.join(' ')})"
    end

    def leaf(l)
      attrs = l.attrs.merge(paint(:fill, l.fill, l))
      attrs.merge!(paint(:stroke, l.stroke, l), "stroke-width": l.width, "stroke-linejoin": "round", "stroke-linecap": "round") if l.stroke
      element(l, attrs)
    end

    def element(l, attrs)
      l.text ? "<text#{write(attrs)}>#{CGI.escapeHTML(l.text)}</text>" : "<#{l.tag}#{write(attrs)}/>"
    end

    def paint(slot, value, leaf)
      case value
      when nil then { slot => "none" }
      when Gradient then { slot => "url(##{gradient(value, leaf)})" }
      else { slot => solid(value), "#{slot}-opacity": value.allbits?(255) ? nil : (value & 255) / 255.0 }
      end
    end

    def solid(rgba) = format("#%06x", rgba >> 8)

    # Gradients are relative to the shape's box. A straight line's box is flat, which
    # SVG refuses to paint, so place the gradient over the stroked box instead.
    def placed(g, leaf)
      xs, ys = leaf.points&.transpose
      return g.attrs unless xs && ((xs.max - xs.min) < 1e-6 || (ys.max - ys.min) < 1e-6)

      x, y, r, b = Group.box(leaf, Matrix::IDENTITY)
      w = r - x
      h = b - y
      at = ->(k, v) { %i[x1 x2 cx].include?(k) ? x + v * w : %i[y1 y2 cy].include?(k) ? y + v * h : v * [w, h].max }
      g.attrs.to_h { |k, v| [k, at[k, v]] }.merge(gradientUnits: "userSpaceOnUse")
    end

    def gradient(g, leaf)
      last = g.stops.size - 1
      stops = g.stops.each_with_index.flat_map do |c, i|
        stop_colors(g.stops, i).map do |seen|
          "<stop#{write(offset: i.fdiv(last), 'stop-color': solid(seen), 'stop-opacity': c.allbits?(255) ? nil : (c & 255) / 255.0)}/>"
        end
      end
      define("<#{g.tag}#{write(placed(g, leaf))}>#{stops.join}</#{g.tag}>")
    end

    # SVG blends color and opacity separately, so a clear stop's unseen color (black) would
    # darken the fade. Use the neighbor's color instead: both of them, one per side, if they differ.
    def stop_colors(stops, i)
      return [stops[i]] unless stops[i].nobits?(255)

      [(stops[i - 1] if i.positive?), stops[i + 1]].compact.uniq
    end

    def clip(list)
      define(%(<clipPath clipPathUnits="userSpaceOnUse">#{list.map { |l, m| element(l, l.attrs.merge(transform: transform(m))) }.join}</clipPath>))
    end

    # Everything except the given shapes.
    def cut(list, soft, shaded)
      box = region(shaded, 1)
      shapes = list.map { |l, m| element(l, l.attrs.merge(transform: transform(m), fill: "#000")) }.join
      shapes = "<g filter=\"url(##{blur(soft, list)})\">#{shapes}</g>" if soft.positive?
      define("<mask#{write(maskUnits: 'userSpaceOnUse', **box)}><rect#{write(**box, fill: '#fff')}/>#{shapes}</mask>")
    end

    # Tight regions matter: renderers allocate and blur the whole box.
    def region(list, margin)
      boxes = list.map { |l, m| Group.box(l, m) }
      return { x: -@width, y: -@height, width: @width * 3, height: @height * 3 } if boxes.empty? || boxes.include?(nil)

      x1, y1, x2, y2 = boxes.transpose.each_with_index.map { |v, i| i < 2 ? (v.min - margin).floor : (v.max + margin).ceil }
      { x: x1, y: y1, width: x2 - x1, height: y2 - y1 }
    end

    def textured(node, depth)
      cover = node.children.first
      grain = node.grain
      return grainy(cover, grain, depth) unless grain.tile

      w, h = cover.attrs.values_at(:width, :height)
      across, down = [w, h].map { |side| (-(grain.tile.fdiv(side).ceil)..grain.tile.fdiv(side).ceil).to_a }
      cell = seamless(cover, grain, depth + 1)
      down.product(across).map do |y, x|
        "#{'  ' * depth}<g#{write(transform: transform(Matrix.translate(x * w, y * h)))}>\n#{cell}#{'  ' * depth}</g>\n"
      end.join
    end

    def grainy(cover, grain, depth)
      box = cover.attrs
      filter = define("<filter#{write(filterUnits: 'userSpaceOnUse', **box, 'color-interpolation-filters': 'sRGB')}>#{turbulence(grain)}" \
                      "<feColorMatrix#{write(values: "0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 #{threshold(grain)}", result: 'n')}/>" \
                      "<feComposite#{write(in: 'SourceGraphic', in2: 'n', operator: 'in')}/></filter>")
      "#{'  ' * depth}<g filter=\"url(##{filter})\">#{leaf(cover)}</g>\n"
    end

    # Noise doesn't repeat, and librsvg ignores stitchTiles. So near the left and top edges, fade
    # into the noise from just past the right and bottom edges, which is what comes before them.
    # Fade the raw noise, as opaque grays, and only then turn it into specks: fading finished
    # specks would wash them out.
    def seamless(cover, grain, depth)
      box = cover.attrs
      pad = "  " * depth
      rows = [0, 1].map do |j|
        noise = [0, 1].map { |i| raw(box, grain, i, j) }
        "#{noise[0]}<g mask=\"url(##{fade(box, :x) { _1 }})\">#{noise[1]}</g>"
      end
      # Mixing two noises brings them closer to the middle, by up to 0.71. Bring the rest as close
      # with a layer of gray, or the fades would have softer specks. `raw` made up for it beforehand.
      even = ->(f) { 1 - Math.sqrt(0.5) / Math.hypot(f, 1 - f) }
      grays = %i[x y].map { |axis| "#{pad}  <rect#{write(**box, fill: '#808080', mask: "url(##{fade(box, axis, &even)})")}/>\n" }
      color = cover.fill
      tint = [24, 16, 8].map { |shift| "0 0 0 0 #{SVG.number(((color >> shift) & 255) / 255.0)}" }.join("  ")
      specks = define("<filter#{write(filterUnits: 'userSpaceOnUse', **box, 'color-interpolation-filters': 'sRGB')}>" \
                      "<feColorMatrix#{write(values: "#{tint}  #{threshold(grain).sub(' ', ' 0 0 0 ')}")}/></filter>")
      opacity = color.allbits?(255) ? nil : (color & 255) / 255.0
      "#{pad}<g#{write(filter: "url(##{specks})", opacity: opacity)}>\n#{pad}  #{rows[0]}\n" \
        "#{pad}  <g mask=\"url(##{fade(box, :y) { _1 }})\">#{rows[1]}</g>\n#{grays.join}#{pad}</g>\n"
    end

    # The noise i cells right and j cells down, as grays with twice the contrast.
    def raw(box, grain, i, j)
      moved = box.merge(x: box[:x] + i * box[:width], y: box[:y] + j * box[:height])
      gray = Array.new(3, "0 0 0 2 -0.5").join("  ")
      filter = define("<filter#{write(filterUnits: 'userSpaceOnUse', **moved, 'color-interpolation-filters': 'sRGB')}>#{turbulence(grain)}" \
                      "<feColorMatrix#{write(values: "#{gray}  0 0 0 0 1")}/></filter>")
      "<g#{write(transform: transform(Matrix.translate(-i * box[:width], -j * box[:height])))}><rect#{write(**moved, filter: "url(##{filter})")}/></g>"
    end

    # A mask over the first quarter of the box. The block turns how much of the far noise shows
    # there, from 1 at the edge to 0, into an opacity.
    def fade(box, axis)
      far = axis == :x ? { x2: 0.25, y2: 0 } : { x2: 0, y2: 0.25 }
      stops = (0..16).map { |i| "<stop#{write(offset: i / 16.0, 'stop-color': '#fff', 'stop-opacity': yield(1 - i / 16.0))}/>" }.join
      ramp = define("<linearGradient#{write(x1: 0, y1: 0, **far)}>#{stops}</linearGradient>")
      define("<mask#{write(maskUnits: 'userSpaceOnUse', **box)}><rect#{write(**box, fill: "url(##{ramp})")}/></mask>")
    end

    def turbulence(grain)
      frequency = [grain.width, grain.height].map { format("%.6f", 0.5 / _1) }.join(" ")
      "<feTurbulence#{write(type: 'fractalNoise', baseFrequency: frequency, numOctaves: 3, seed: grain.seed)}/>"
    end

    # The noise becomes the opacity of whatever color it is applied to: a factor and an offset for it.
    # Fractal noise bunches around the middle, so `amount` moves a threshold through the part that is really used.
    def threshold(grain)
      level = 0.5 + (0.5 - grain.amount) * 0.6
      "#{SVG.number(grain.contrast)} #{SVG.number(0.5 - level * grain.contrast)}"
    end

    def blur(amount, list)
      box = region(list, amount * 3 + 1)
      define("<filter#{write(filterUnits: 'userSpaceOnUse', **box, 'color-interpolation-filters': 'sRGB')}>" \
             "<feGaussianBlur#{write(stdDeviation: amount)}/></filter>")
    end
  end

  # SVG to PNG through librsvg's command-line tool.
  module Raster
    MAX = 16_384 # hard limit for one image
    WRAP = 8192  # strips wrap here: a texture size nearly every GPU takes

    module_function

    def available? = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? { File.executable?(File.join(_1, "rsvg-convert")) }

    # A PNG as a drawable leaf, w x h units big.
    def image(png, w, h)
      Leaf.new(tag: :image, attrs: { width: w, height: h, href: "data:image/png;base64,#{[png].pack('m0')}" })
    end

    # One frame at a density. librsvg drops what is off the image before blurring,
    # which would show at a tile's seams, so tiles with blurs get a margin, then a crop.
    def frame(canvas, width, height, density, tile)
      pad = tile ? canvas.reach.ceil : 0
      return png(SVG.document(canvas, width, height), width * density, height * density) if pad.zero?

      w = width + 2 * pad
      h = height + 2 * pad
      big = png(SVG.document(Group.new([canvas], matrix: Matrix.translate(pad, pad)), w, h), w * density, h * density)
      crop = Group.new([image(big, w, h)], matrix: Matrix.translate(-pad, -pad))
      png(SVG.document(crop, width, height), width * density, height * density)
    end

    def png(svg, width, height)
      raise Error, "PNG would be #{width}x#{height}; the limit is #{MAX} px a side. Use a lower --density, or split the sheet" if [width, height].max > MAX

      out, err, status = Open3.capture3("rsvg-convert", "--unlimited", "-w", width.to_s, "-h", height.to_s, stdin_data: svg, binmode: true)
      raise Error, "rsvg-convert failed: #{err}" unless status.success?

      out
    end
  end
end
