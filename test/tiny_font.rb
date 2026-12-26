# frozen_string_literal: true

# Builds a real TrueType font for tests: a space and some letters, all plain boxes, 1000 units per em.
module TinyFont
  module_function

  # boxes: { "A" => [left, bottom, right, top, width] }
  # kern: { "AB" => -50 }
  def build(boxes, kern: {})
    codes = [32, *boxes.keys.map(&:ord)]
    shapes = [nil, nil, *boxes.values]
    outlines = shapes.map { |b| b ? box(*b.first(4)) : "" }
    offsets = outlines.each_with_object([0]) { |o, list| list << list.last + o.bytesize }
    widths = [500, 300, *boxes.values.map(&:last)]
    pairs = kern.map { |pair, by| [*pair.chars.map { |c| codes.index(c.ord) + 1 }, by & 0xFFFF] }.sort
    pack({
      "cmap" => [0, 1, 3, 1].pack("n*") + [12].pack("N") + cmap(codes),
      "glyf" => outlines.join,
      "head" => [1, 0, 1, 0, 0, 0x5F0F3CF5].pack("nnnnNN") + [0, 1000].pack("nn") + "\0" * 16 + [0, 0, 1000, 1000, 0, 8, 2, 1, 0].pack("n*"),
      "hhea" => [1, 0, 800, 65_336, 0, 1000, 0, 0, 1000, 1, 0, 0, 0, 0, 0, 0, 0, shapes.size].pack("n*"),
      "hmtx" => widths.zip(shapes).flat_map { |w, b| [w, b ? b[0] : 0] }.pack("n*"),
      **(pairs.empty? ? {} : { "kern" => [0, 1, 0, 14 + 6 * pairs.size, 1, pairs.size, 6, 0, 0, *pairs.flatten].pack("n*") }),
      "loca" => offsets.pack("N*"),
      "maxp" => [1, 0, shapes.size, 4, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0].pack("n*")
    })
  end

  def box(x1, y1, x2, y2)
    [1, x1, y1, x2, y2, 3, 0].pack("n*") + "\1" * 4 + [x1, 0, x2 - x1, 0, y1, y2 - y1, 0, y1 - y2].pack("n*")
  end

  # Format 4, one segment per character.
  def cmap(codes)
    list = codes.each_with_index.map { |c, i| [c, i + 1] }.sort + [[0xFFFF, 0]]
    ends = list.map(&:first)
    deltas = list.map { |c, glyph| (glyph - c) & 0xFFFF }
    [4, 16 + 8 * list.size, 0, list.size * 2, 0, 0, 0, *ends, 0, *ends, *deltas, *Array.new(list.size, 0)].pack("n*")
  end

  def pack(tables)
    at = 12 + 16 * tables.size
    head = [0x00010000, tables.size, 0, 0, 0].pack("Nn4")
    body = +""
    tables.each do |tag, data|
      head << tag << [0, at + body.bytesize, data.bytesize].pack("N3")
      body << data.b << "\0" * (-data.bytesize % 4)
    end
    head.b + body.b
  end
end
