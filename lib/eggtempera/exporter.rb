# frozen_string_literal: true

require "etc"
require "fileutils"
require "json"

module Eggtempera
  # Packs frames into PNGs (and SVGs, for vectors) with an Aseprite-style JSON sidecar.
  class Exporter
    def initialize(script, dir, densities: [1])
      @script = script
      @dir = dir
      @densities = densities
    end

    # Writes everything and returns a machine-readable summary.
    def write(preview_scale: nil)
      FileUtils.mkdir_p(File.join(@dir, "preview"))
      rasterize_frames if raster?
      sprites = together(@script.sprites.values) do |s|
        describe(s).merge(pack(s.name, [s], 0, s.frames.size * s.width), preview: preview(s, preview_scale))
      end
      sheets = together(@script.sheets.values) do |s|
        packed = pack(s.name, s.sprites, s.padding, atlas: !s.font)
        { name: s.name, kind: s.font ? :font : :sheet, **packed, preview: sheet_preview(s, preview_scale) }
      end
      metadata = save("#{metadata_name}.json5", JSON5.write(everything))
      warnings = @script.warnings
      if drawings.any?(&:vector) && !raster?
        warnings += ["rsvg-convert is not installed, so vector drawings were saved as SVG only. " \
                     "Install librsvg (librsvg2-bin on Debian and Ubuntu) for PNGs and previews"]
      end
      { ok: true, sprites: sprites, sheets: sheets, metadata: metadata, warnings: warnings }
    end

    def everything
      fonts = @script.sheets.select { |_, s| s.font }.transform_values { font_metadata(_1) }
      { sprites: @script.sprites.transform_values { metadata(_1) }, fonts: (fonts unless fonts.empty?) }.compact
    end

    # What a game needs to set text with a font sheet, in 1x pixels from the pen on the baseline.
    def font_metadata(sheet)
      _, rects, = place(sheet.sprites, sheet.padding)
      spots = sheet.chars.zip(rects).to_h
      info = sheet.font
      chars = info[:chars].to_h { |char, c| [char, { **(spots[char] || { x: 0, y: 0, w: 0, h: 0 }), **c }] }
      out = { images: images(sheet.name, sheet.sprites.first.vector), **info, chars: chars }
      out[:kerning].empty? ? out.except(:kerning) : out
    end

    def describe(sprite)
      colors = Hash.new(0)
      sprite.frames.each { |f| f.canvas.colors.each { |c, n| colors[c] += n } }
      { name: sprite.name, kind: sprite.vector ? :vector : :pixel, width: sprite.width, height: sprite.height,
        frames: sprite.frames.size, tags: sprite.tags.to_h { |tag, from, to| [tag, [from, to]] },
        bounds: sprite.frames.map { |f| sprite.tile ? [0, 0, sprite.width, sprite.height] : f.canvas.bounds },
        colors: colors.sort_by { |c, n| [-n, c] }.to_h { |c, n| [@script.color_name(c), n] } }
    end

    # What a game needs to load one sprite. Everything is in 1x pixels.
    def metadata(sprite)
      out = { images: images(sprite.name, sprite.vector),
              w: sprite.width, h: sprite.height, origin_x: sprite.origin[0], origin_y: sprite.origin[1],
              px_per_unit: sprite.px_per_unit || @script.scale }.compact
      out[:tile] = true if sprite.tile
      if sprite.frames.size > 1
        _, rects, = place([sprite], 0, sprite.frames.size * sprite.width)
        out[:frames] = sprite.frames.zip(rects).map { |f, r| { x: r[:x], y: r[:y], ms: f.ms } }
        out[:tags] = sprite.tags.to_h do |tag, first, last|
          play = sprite.frames[first].play
          [tag, { first: first, last: last, play: (play.to_s unless play == :forward) }.compact]
        end
      end
      out[:meta] = sprite.meta unless sprite.meta.empty?
      out
    end

    private

    def drawings = @script.sprites.values + @script.sheets.values.select(&:font).flat_map(&:sprites)

    def images(name, vector)
      densities = !vector ? [1] : raster? ? @densities : []
      densities.to_h { |n| [n.to_s, "#{file_name(name, n)}.png"] }
    end

    # Named after the script, so several can render into one folder.
    def metadata_name = @script.path == "(stdin)" ? "stdin" : File.basename(@script.path, ".*")

    def file_name(name, density) = density == 1 ? name.to_s : "#{name}@#{density}x"

    # Rasterizing happens in rsvg-convert processes, so a few threads really do overlap.
    def together(list, limit = [Etc.nprocessors, 4].min)
      results = Array.new(list.size)
      queue = Queue.new(list.each_index.to_a).close
      Array.new([limit, list.size].min) do
        Thread.new do
          Thread.current.report_on_exception = false
          while (i = queue.pop)
            results[i] = yield(list[i])
          end
        end
      end.each(&:value)
      results
    end

    # A renderer's buffers are as big as the whole image for every masked shape, so
    # big sheets are slow in one go. Draw each frame once, small, and join them.
    def rasterize_frames
      jobs = drawings.select(&:vector).flat_map { |s| s.frames.product(@densities).map { |f, n| [s, f, n] } }
      pngs = together(jobs) do |s, f, n|
        Raster.frame(f.canvas, s.width, s.height, n, s.tile)
      end
      @frame_pngs = {}.compare_by_identity
      jobs.zip(pngs) { |(_, f, n), png| (@frame_pngs[f] ||= {})[n] = png }
    end

    def picture_of(sprite, frame, n) = Raster.image(@frame_pngs[frame][n], sprite.width, sprite.height)

    # The sheet as placed images instead of shapes.
    def montage(items, rects, n)
      Group.new(items.zip(rects).map do |(s, f), r|
        Group.new([picture_of(s, f, n)], matrix: Matrix.translate(r[:x], r[:y]))
      end)
    end

    def raster? = @raster.nil? ? @raster = Raster.available? : @raster

    def save(name, data)
      path = File.join(@dir, name)
      File.binwrite(path, data)
      path
    end

    def preview(sprite, scale)
      return save("preview/#{sprite.name}.png", PNG.encode(Preview.new(sprite, scale).render)) unless sprite.vector

      save("preview/#{sprite.name}.png", VectorPreview.new(sprite, scale).png { |f| picture_of(sprite, f, @densities.max) }) if raster?
    end

    def sheet_preview(sheet, scale)
      items, rects, width, height = place(sheet.sprites, sheet.padding)
      whole = Sprite.new(name: sheet.name, width: width, height: height, frames: [Frame.new(nil, nil, 0)])
      if items.first[0].vector
        return unless raster?

        png = VectorPreview.new(whole, scale).png { montage(items, rects, @densities.max) }
      else
        whole.frames[0].canvas = compose(items, rects, width, height)
        png = PNG.encode(Preview.new(whole, scale || (768 / [width, height].max).clamp(1, 8)).render)
      end
      save("preview/#{sheet.name}.png", png)
    end

    def pack(name, sprites, pad, limit = nil, atlas: true)
      items, rects, width, height = place(sprites, pad, limit)
      picture = compose(items, rects, width, height)
      return files(name, PNG.encode(picture), (atlas(name, sprites, items, rects, width, height) if atlas)) if picture.is_a?(Canvas)

      svg = SVG.document(picture, width, height)
      out = { svg: save("#{name}.svg", svg) }
      return out unless raster?

      made = @densities.map do |n|
        file = file_name(name, n)
        png = if items.size == 1 then @frame_pngs[items[0][1]][n]
              else Raster.png(SVG.document(montage(items, rects, n), width, height), width * n, height * n)
              end
        files(file, png, (atlas(file, sprites, items, rects, width, height, n) if atlas))
      end
      out.merge(made.first, made.size > 1 ? { densities: @densities.zip(made).to_h } : {})
    end

    def files(file, png, json)
      { png: save("#{file}.png", png), json: json && save("#{file}.json", "#{JSON.pretty_generate(json)}\n") }.compact
    end

    # Shelf packing in declaration order. A sprite's frames share one row unless
    # that row would be too wide for a PNG.
    def place(sprites, pad, limit = nil)
      items = sprites.flat_map { |s| s.frames.each_with_index.map { |f, i| [s, f, i] } }
      limit ||= [Math.sqrt(items.sum { |s,| (s.width + pad) * (s.height + pad) }).ceil,
                 sprites.map { |s| s.frames.size * (s.width + pad) - pad }.max].max
      widest = Raster::WRAP / @densities.max
      limit = [limit, widest].min
      x = y = shelf = 0
      rects = items.map do |s, _, i|
        strip = s.frames.size * (s.width + pad) - pad
        (x = 0; y += shelf + pad; shelf = 0) if x.positive? && (x + s.width > limit || (i.zero? && x + strip > limit))
        rect = { x: x, y: y, w: s.width, h: s.height }
        x += s.width + pad
        shelf = [shelf, s.height].max
        rect
      end
      [items, rects, rects.map { _1[:x] + _1[:w] }.max, rects.map { _1[:y] + _1[:h] }.max]
    end

    def compose(items, rects, width, height)
      unless items.first[0].vector
        canvas = Canvas.new(width, height)
        items.zip(rects) { |(_, f), r| canvas.blit(f.canvas, r[:x], r[:y]) }
        return canvas
      end
      return items[0][1].canvas if items.size == 1

      Group.new(items.zip(rects).map do |(s, f), r|
        # Keep each frame inside its own cell.
        cell = Leaf.new(tag: :rect, attrs: { x: 0, y: 0, width: s.width, height: s.height })
        Group.new([f.canvas], matrix: Matrix.translate(r[:x], r[:y]), clip: [[cell, Matrix::IDENTITY]])
      end)
    end

    def atlas(file, sprites, items, rects, width, height, n = 1)
      starts = {}.compare_by_identity
      items.each_with_index { |(s, _, i), at| starts[s] = at if i.zero? }
      prefix = ->(s) { sprites.size > 1 ? "#{s.name}_" : "" }
      { frames: items.zip(rects).map do |(s, f, i), r|
          { filename: "#{s.name}_#{i}", frame: r.transform_values { _1 * n }, rotated: false, trimmed: false,
            spriteSourceSize: { x: 0, y: 0, w: s.width * n, h: s.height * n },
            sourceSize: { w: s.width * n, h: s.height * n }, duration: f.ms }
        end,
        meta: {
          app: "eggtempera", version: VERSION, image: "#{file}.png", format: "RGBA8888",
          size: { w: width * n, h: height * n }, scale: n.to_s,
          frameTags: sprites.flat_map do |s|
            s.tags.map do |tag, a, b|
              { name: "#{prefix[s]}#{tag}", from: starts[s] + a, to: starts[s] + b, direction: s.frames[a].play.to_s }
            end
          end,
          slices: sprites.map do |s|
            { name: s.name, keys: [{ frame: starts[s], bounds: { x: 0, y: 0, w: s.width * n, h: s.height * n },
                                     pivot: { x: s.origin[0] * n, y: s.origin[1] * n } }] }
          end
        } }
    end
  end
end
