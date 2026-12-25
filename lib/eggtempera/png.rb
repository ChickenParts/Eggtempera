# frozen_string_literal: true

require "zlib"

module Eggtempera
  # Minimal RGBA PNG encoder. No timestamps, so equal pixels give equal bytes.
  module PNG
    module_function

    def encode(canvas)
      raw = canvas.px.each_slice(canvas.width).map { |row| "\0".b + row.pack("N*") }.join
      "\x89PNG\r\n\x1a\n".b +
        chunk("IHDR", [canvas.width, canvas.height, 8, 6, 0, 0, 0].pack("NNC5")) +
        chunk("IDAT", Zlib::Deflate.deflate(raw, 9)) +
        chunk("IEND", "".b)
    end

    def chunk(type, data)
      body = type.b + data
      [data.bytesize].pack("N") + body + [Zlib.crc32(body)].pack("N")
    end
  end
end
