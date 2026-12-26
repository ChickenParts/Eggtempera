# frozen_string_literal: true

require "cgi/escape"
require "fileutils"
require "open3"
require "tmpdir"

module Eggtempera
  # A font file. librsvg lays out the text and hands back the letters as paths, so nothing
  # depends on the fonts installed. It draws little boxes, without complaint, for a file it
  # can't read or a character the font lacks, so both are checked here.
  class Typeface
    # Path data and points on it for one line of text, 1 em = EM units, starting at 0, 0.
    # width is how far the text moves the pen, spaces included.
    Row = Struct.new(:data, :points, :width)

    EM = 1000
    # librsvg drops text that is wholly off its canvas, so lay it out in the middle of a huge one.
    MIDDLE = 2_000_000
    PAIR = /(#{Path::NUMBER})[\s,]*(#{Path::NUMBER})/

    def initialize(path)
      @path = path
      @bytes = File.binread(path)
      @tables = read_tables
      raise Error, "has no letter outlines (a bitmap or color font?)" unless %w[glyf CFF\  CFF2].any? { @tables.key?(_1) }

      @maps = read_maps
      raise Error, "has no Unicode character table" if @maps.empty?

      @rows = {}
    rescue NoMethodError, TypeError, RangeError, ArgumentError
      raise Error, "is damaged"
    end

    # Characters the font can't draw. An accented letter may also be put together from its parts.
    def missing(string)
      string.unicode_normalize(:nfc).each_char.uniq.reject do |char|
        parts = char.unicode_normalize(:nfd)
        char.match?(/[\p{Cf}\u{FE00}-\u{FE0F}\r\n\t\u00A0]/) || glyph?(char) || (parts.size > 1 && parts.each_char.all? { glyph?(_1) })
      end
    end

    def row(string) = @rows[string] ||= measure(string.tr("\t", " "))

    private

    def measure(string)
      check_used unless @used
      return Row.new("", [], 0) if string.empty?
      # Spaces draw nothing to measure, so put them between two letters-worth of ink.
      return Row.new("", [], measure("#{probe}#{string}#{probe}").width - measure(probe * 2).width) if string.strip.empty?

      # The same text starting and ending at 0: the shift between them is its width.
      place = %(x="#{MIDDLE}" y="#{MIDDLE}" font-size="#{EM}" font-family="x" xml:space="preserve")
      paths = outlines(%w[start end].map { %(<text #{place} text-anchor="#{_1}">#{CGI.escapeHTML(string)}</text>) }.join)
      return Row.new("", [], 0) if string.match?(/\A[\s\p{Cf}]*\z/) && paths.empty?
      raise Error, "drew nothing for #{string.inspect}; the font file may be damaged" if paths.empty?

      plain = paths.size == 2 && paths.none? { _1.match?(/[^MLCZ\d\s.,+-]/) }
      raise Error, "rsvg-convert gave unexpected outlines for #{string.inspect}" unless plain

      first, last = paths.map { Path.trace(_1) }
      width = first.map(&:first).min - last.map(&:first).min
      Row.new(paths[0].gsub(PAIR) { "#{SVG.number($1.to_f - MIDDLE)} #{SVG.number($2.to_f - MIDDLE)}" },
              first.map { |x, y| [x - MIDDLE, y - MIDDLE] }, width)
    end

    # Any character that should leave ink. Icon fonts have theirs far past the letters.
    def probe
      @probe ||= [0x21..0x7E, 0xA1..0xAC, 0xAE..0x2FF, 0x370..0x1FFF, 0x2070..0xD7FF, 0xE000..0xFDFF, 0x1F000..0x1FAFF].each do |range|
        code = range.find { glyph?([_1].pack("U")) }
        break [code].pack("U") if code
      end
      @probe.is_a?(String) ? @probe : raise(Error, "found nothing to draw in this font")
    end

    # librsvg skips a font it finds broken, and draws the same boxes as with no font at all.
    def check_used
      @used = true
      letter = %(<text x="#{MIDDLE}" y="#{MIDDLE}" font-size="#{EM}" font-family="x">#{CGI.escapeHTML(probe)}</text>)
      with, without = [config, config(empty: true)].map { |setup| outlines(letter, setup) }
      raise Error, "cannot use this font file; it may be damaged" if with == without
    end

    def outlines(body, setup = config)
      raise Error, "needs `rsvg-convert` to read font files, and it isn't installed" unless Raster.available?

      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="#{MIDDLE * 2}" height="#{MIDDLE * 2}">#{body}</svg>)
      env = { "FONTCONFIG_FILE" => setup, "PANGOCAIRO_BACKEND" => "fc" }
      out, err, status = Open3.capture3(env, "rsvg-convert", "--unlimited", "-f", "svg", stdin_data: svg)
      raise Error, "rsvg-convert failed: #{err}" unless status.success?

      # Each path ends with a stray move to where the pen stopped.
      out.scan(/<path[^>]* d="([^"]*)"/).map { |(data)| data.sub(/M[^A-Z]*\z/, "").strip }.reject(&:empty?)
    end

    # A font setup in which this is the only font, or with no fonts.
    def config(empty: false)
      (@configs ||= {})[empty] ||= begin
        home = Dir.mktmpdir("eggtempera")
        at_exit { FileUtils.remove_entry(home, true) }
        FileUtils.mkdir("#{home}/fonts")
        File.binwrite("#{home}/fonts/font#{File.extname(@path)}", @bytes) unless empty
        dir = CGI.escapeHTML(home)
        File.write("#{home}/fonts.conf", %(<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd">) +
                                         "<fontconfig><dir>#{dir}/fonts</dir><cachedir>#{dir}/cache</cachedir></fontconfig>")
        "#{home}/fonts.conf"
      end
    end

    # --- the font file: big-endian tables, listed at the start ---

    def u16(at) = @bytes.unpack1("n", offset: at)
    def u32(at) = @bytes.unpack1("N", offset: at)

    def read_tables
      kind = @bytes[0, 4]
      raise Error, "is a web font. Convert it to .ttf or .otf" if %w[wOFF wOF2].include?(kind)
      raise Error, "is a collection of fonts. Extract one as .ttf or .otf" if kind == "ttcf"
      raise Error, "is not a .ttf or .otf font" unless ["\0\1\0\0".b, "OTTO", "true"].include?(kind)

      Array.new(u16(4)) do |i|
        at, size = @bytes.unpack("NN", offset: 20 + 16 * i)
        raise Error, "is cut short or damaged" if at + size > @bytes.bytesize

        [@bytes[12 + 16 * i, 4], at]
      end.to_h
    end

    # Offsets of the character maps we can read. Symbol fonts keep their letters at U+F000 and up.
    def read_maps
      cmap = @tables["cmap"] or return []
      Array.new(u16(cmap + 2)) { |i| [u16(cmap + 4 + 8 * i), u16(cmap + 6 + 8 * i), cmap + u32(cmap + 8 + 8 * i)] }
           .select { |platform, encoding, at| (platform.zero? || (platform == 3 && [0, 1, 10].include?(encoding))) && [4, 6, 12].include?(u16(at)) }
           .map { |platform, encoding, at| [at, platform == 3 && encoding.zero?] }
    end

    def glyph?(char)
      @maps.any? do |at, symbol|
        glyph(at, char.ord).positive? || (symbol && char.ord < 256 && glyph(at, 0xF000 + char.ord).positive?)
      end
    end

    def glyph(at, code)
      case u16(at)
      when 4 then segment_glyph(at, code)
      when 6
        i = code - u16(at + 6)
        i.between?(0, u16(at + 8) - 1) ? u16(at + 10 + 2 * i) : 0
      when 12
        i = (0...u32(at + 12)).bsearch { |n| u32(at + 20 + 12 * n) >= code } or return 0
        first = u32(at + 16 + 12 * i)
        code >= first ? u32(at + 24 + 12 * i) + code - first : 0
      end
    end

    def segment_glyph(at, code)
      return 0 if code > 0xFFFF

      size = u16(at + 6) # twice the number of segments
      i = (0...size / 2).bsearch { |n| u16(at + 14 + 2 * n) >= code } or return 0
      first, delta, range = [0, 1, 2].map { |n| u16(at + 16 + size * (n + 1) + 2 * i) }
      return 0 if code < first
      return (code + delta) & 0xFFFF if range.zero?

      found = u16(at + 16 + size * 3 + 2 * i + range + 2 * (code - first))
      found.zero? ? 0 : (found + delta) & 0xFFFF
    end
  end
end
