# frozen_string_literal: true

module Eggtempera
  # A plain grid of 0xRRGGBBAA pixels.
  class Canvas
    attr_reader :width, :height, :px

    def initialize(width, height, px = nil)
      @width = width
      @height = height
      @px = px || Array.new(width * height, 0)
    end

    def copy = Canvas.new(width, height, px.dup)
    def recolor(swap) = Canvas.new(width, height, px.map { swap.fetch(_1, _1) })
    def empty? = px.all?(&:zero?)
    def colors = px.reject(&:zero?).tally
    def inside?(x, y) = x >= 0 && y >= 0 && x < width && y < height
    def [](x, y) = inside?(x, y) ? px[y * width + x] : 0
    def []=(x, y, rgba)
      px[y * width + x] = rgba if inside?(x, y)
    end

    def each
      px.each_with_index { |c, i| yield i % width, i / width, c }
    end

    def fill_rect(x, y, w, h, rgba)
      x2 = [x + w, width].min
      x = [x, 0].max
      return if x2 <= x

      ([y, 0].max...[y + h, height].min).each { |row| px.fill(rgba, row * width + x, x2 - x) }
    end

    # Copy another canvas in, replacing whatever is there.
    def blit(other, x, y)
      other.each { |ox, oy, c| self[x + ox, y + oy] = c }
    end

    def flip(axis)
      out = Canvas.new(width, height)
      each do |x, y, c|
        out[axis == :y ? x : width - 1 - x, axis == :x ? y : height - 1 - y] = c
      end
      out
    end

    # Clockwise quarter turns.
    def rotate(turns)
      (turns % 4).times.reduce(self) do |src, _|
        out = Canvas.new(src.height, src.width)
        src.each { |x, y, c| out[src.height - 1 - y, x] = c }
        out
      end
    end

    # [x, y, w, h] of the non-transparent pixels, or nil if empty.
    def bounds
      xs = []
      ys = []
      each { |x, y, c| (xs << x; ys << y) unless c.zero? }
      return if xs.empty?

      [xs.min, ys.min, xs.max - xs.min + 1, ys.max - ys.min + 1]
    end
  end
end
