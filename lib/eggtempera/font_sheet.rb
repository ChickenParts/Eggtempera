# frozen_string_literal: true

module Eggtempera
  # Draws each character of a font as its own small picture, for a game to set text with.
  # All pictures are equally tall, so a gradient or shade across them lines up between letters.
  class FontSheet
    # Where one character goes: ink box around the pen's start on the baseline, and the step to the next.
    Glyph = Struct.new(:box, :advance)

    # face: a Typeface, or :small / :big
    def initialize(script, name, font, face, size, chars)
      @script = script
      @name = name
      @font = font
      @face = face
      @size = size
      @chars = chars
      @glyphs = face.is_a?(Symbol) ? pixel_glyphs : outline_glyphs
      boxes = @glyphs.values.filter_map(&:box)
      raise Error, "none of the characters draw anything" if boxes.empty?

      @top = boxes.map { _1[1] }.min
      @bottom = boxes.map { _1[3] }.max
    end

    # A Sheet whose `font` is the metadata, still without places in the image.
    def sheet(color, margin, padding, kerning, &passes)
      inked = @glyphs.select { |_, g| g.box }
      sprites = inked.map { |char, g| picture(char, g, color, margin, &passes) }
      chars = @glyphs.transform_values do |g|
        g.box ? { dx: g.box[0] - margin, dy: @top - margin, advance: g.advance } : { dx: 0, dy: 0, advance: g.advance }
      end
      pixel = @face.is_a?(Symbol)
      info = { size: pixel ? Font::SIZES[@face][:ascent] : @size,
               line_height: pixel ? Font::SIZES[@face][:line] : (@size * 1.2).round(2),
               ascent: -@top, descent: @bottom, chars: chars, kerning: pixel || !kerning ? {} : pairs(inked.keys) }
      Sheet.new(@name, sprites, padding, info, inked.keys)
    end

    private

    def pixel_glyphs
      @chars.to_h do |char|
        xs, ys = Font.points(char, @face).transpose
        up = Font::SIZES[@face][:ascent]
        [char, Glyph.new(xs && [xs.min, ys.min - up, xs.max + 1, ys.max + 1 - up], Font.advance(char, @face))]
      end
    end

    def outline_glyphs
      zoom = @size.fdiv(Typeface::EM)
      @chars.zip(@face.rows(@chars)).to_h do |char, row|
        xs, ys = row.points.transpose
        box = xs && [xs.min, ys.min, xs.max, ys.max].map { (_1 * zoom).round(3) }
        [char, Glyph.new(box && [box[0].floor, box[1].floor, box[2].ceil, box[3].ceil], (row.width * zoom).round(2))]
      end
    end

    def picture(char, glyph, color, margin, &passes)
      left, _, right, = glyph.box
      width = right - left + 2 * margin
      height = @bottom - @top + 2 * margin
      vector = !@face.is_a?(Symbol)
      raise Error, "letters would be #{width}x#{height}; the limit is #{vector ? 4096 : 1024} px" if [width, height].max > (vector ? 4096 : 1024)

      font = @font
      size = @size
      x = margin - left
      y = margin - @top - (vector ? 0 : Font::SIZES[@face][:ascent])
      frames = (vector ? VectorPainter : Painter).new(@script, @name, width, height, fps: 8).paint_sprite do
        vector ? text(x, y, char, color, size: size, font: font) : text(x, y, char, color, font: font)
        instance_exec(char, &passes) if passes
      end
      raise Error, "the block draws on each letter and can't have animation frames" unless frames.size == 1 && frames[0].tag.nil?

      Sprite.new(name: @name, width: width, height: height, origin: [x, margin - @top], frames: frames, vector: vector, meta: {})
    end

    # { "A" => { "V" => -2.1 } }: how much to move V when it follows A.
    def pairs(chars)
      zoom = @size.fdiv(Typeface::EM)
      @face.kerning(chars).each_with_object({}) do |((a, b), shift), out|
        shift = (shift * zoom).round(2)
        (out[a] ||= {})[b] = shift if shift.abs >= 0.05
      end
    end
  end
end
