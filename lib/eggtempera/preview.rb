# frozen_string_literal: true

module Eggtempera
  # An enlarged view for the agent to look at: checkerboard, 8px rulers, frame labels.
  class Preview
    BG = 0x20222aff
    LIGHT = 0x9a9aa2ff
    DARK = 0x86868eff
    INK = 0xe8e8f0ff
    GUIDE = 0x00000030
    MARGIN = 18
    MAX_WIDTH = 1200

    def initialize(sprite, scale = nil)
      @sprite = sprite
      @scale = scale || (256 / [sprite.width, sprite.height].max).clamp(1, 16)
    end

    def render
      w = @sprite.width * @scale
      h = @sprite.height * @scale
      cells = @sprite.frames.each_with_index.map { |f, i| [f.canvas, "#{i} #{f.tag}".strip, @scale, w, h] }
      cells << [tiled, "3X3", [@scale / 3, 1].max, *[[@scale / 3, 1].max * 3].flat_map { [_1 * @sprite.width, _1 * @sprite.height] }] if @sprite.tile

      cell_w = cells.map { _1[3] }.max + MARGIN
      cell_h = cells.map { _1[4] }.max + MARGIN * 2
      columns = (MAX_WIDTH / cell_w).clamp(1, cells.size)
      @out = Canvas.new(columns * cell_w + MARGIN, cells.size.ceildiv(columns) * cell_h, nil)
      @out.px.fill(BG)
      cells.each_with_index do |(canvas, label, scale), i|
        draw(canvas, label, scale, MARGIN + i % columns * cell_w, MARGIN + i / columns * cell_h)
      end
      @out
    end

    private

    def tiled
      big = Canvas.new(@sprite.width * 3, @sprite.height * 3)
      9.times { |i| big.blit(@sprite.frames.first.canvas, i % 3 * @sprite.width, i / 3 * @sprite.height) }
      big
    end

    def draw(canvas, label, scale, left, top)
      canvas.each do |x, y, c|
        back = (x / 4 + y / 4).even? ? LIGHT : DARK
        back = Color.over(back, c) unless c.zero?
        @out.fill_rect(left + x * scale, top + y * scale, scale, scale, back)
      end
      rulers(canvas, scale, left, top) if scale >= 4
      write(label, left, top + canvas.height * scale + 5, 2)
    end

    def rulers(canvas, scale, left, top)
      (0...canvas.width).step(8) do |x|
        write(x.to_s, left + x * scale, top - 8, 1)
        canvas.height.times { |y| (y * scale...(y + 1) * scale).each { shade(left + x * scale, top + _1) } } if x.positive?
      end
      (0...canvas.height).step(8) do |y|
        write(y.to_s, left - 2 - Font.width(y.to_s), top + y * scale, 1)
        (canvas.width * scale).times { shade(left + _1, top + y * scale) } if y.positive?
      end
    end

    def shade(x, y) = @out[x, y] = Color.over(@out[x, y], GUIDE)

    def write(string, x, y, scale)
      Font.points(string) { "00000" }.each { |px, py| @out.fill_rect(x + px * scale, y + py * scale, scale, scale, INK) }
    end
  end

  # The vector version: built as one SVG and rasterized. --scale is a zoom factor.
  class VectorPreview
    MARGIN = 28

    def initialize(sprite, scale = nil)
      @sprite = sprite
      @scale = scale || (sprite.frames.size > 1 ? 360 : 768).fdiv([sprite.width, sprite.height].max)
    end

    # Yields each frame for something to draw in its place.
    def png(&picture)
      w = @sprite.width * @scale
      h = @sprite.height * @scale
      frames = @sprite.frames
      count = frames.size + (@sprite.tile ? 1 : 0)
      columns = (1500 / (w + MARGIN)).floor.clamp(1, count)
      width = (columns * (w + MARGIN) + MARGIN).ceil
      height = (count.ceildiv(columns) * (h + MARGIN * 2)).ceil
      contents = frames.each_with_index.map { |f, i| cell(f, i, picture[f]) }
      contents << repeated(picture[frames.first]) if @sprite.tile
      cells = contents.each_with_index.map do |content, i|
        Group.new(content, matrix: [@scale, 0, 0, @scale, MARGIN + i % columns * (w + MARGIN), MARGIN + i / columns * (h + MARGIN * 2)])
      end
      # Filter and mask regions are sized from the document, so make sure they cover a sprite.
      root = Group.new([box(0, 0, width, height, Preview::BG), *cells])
      Raster.png(SVG.document(root, [width, @sprite.width].max, [height, @sprite.height].max)
                    .sub(/viewBox="[^"]*"/, %(viewBox="0 0 #{width} #{height}")), width, height)
    end

    private

    def box(x, y, w, h, color) = Leaf.new(tag: :rect, attrs: { x: x, y: y, width: w, height: h }, fill: color)

    def cell(frame, index, picture)
      w = @sprite.width
      h = @sprite.height
      check = [w, h].max / 16.0
      squares = (0...(h / check).ceil).flat_map do |row|
        (0...(w / check).ceil).select { (_1 + row).odd? }.map { |col| "M#{num(col * check)} #{num(row * check)}h#{num(check)}v#{num(check)}h#{num(-check)}z" }
      end
      edge = [[Leaf.new(tag: :rect, attrs: { x: 0, y: 0, width: w, height: h }), Matrix::IDENTITY]]
      content = [box(0, 0, w, h, Preview::LIGHT), path(squares.join, Preview::DARK), picture]
      [Group.new(content, clip: edge), *rulers(w, h), label("#{index} #{frame.tag}".strip, 0, h + 8 / @scale, 2)]
    end

    # The first frame three by three, to check the seams.
    def repeated(picture)
      w = @sprite.width
      h = @sprite.height
      copies = Array.new(9) { |i| Group.new([picture], matrix: [1 / 3.0, 0, 0, 1 / 3.0, i % 3 * w / 3.0, i / 3 * h / 3.0]) }
      [box(0, 0, w, h, Preview::LIGHT), *copies, label("3X3", 0, h + 8 / @scale, 2)]
    end

    def rulers(w, h)
      step = [1, 2, 5].product([1, 10, 100, 1000]).map { _1 * _2 }.sort.find { _1 >= [w, h].max / 10.0 }
      thin = 1 / @scale
      (0..w).step(step).flat_map { |x| [box(x, 0, thin, h, Preview::GUIDE), label(x.to_s, x, -8 / @scale, 1)] } +
        (0..h).step(step).flat_map do |y|
          [box(0, y, w, thin, Preview::GUIDE), label(y.to_s, -(Font.width(y.to_s) + 3) / @scale, y, 1)]
        end
    end

    def label(string, x, y, size)
      dots = Font.points(string) { "00000" }.map { |px, py| "M#{px} #{py}h1v1h-1z" }.join
      Group.new([path(dots, Preview::INK)], matrix: [size / @scale, 0, 0, size / @scale, x, y])
    end

    def path(data, color) = Leaf.new(tag: :path, attrs: { d: data }, fill: color)
    def num(value) = SVG.number(value)
  end
end
