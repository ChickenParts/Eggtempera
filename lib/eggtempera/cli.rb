# frozen_string_literal: true

require "optparse"
require_relative "../eggtempera"

module Eggtempera
  class CLI
    REFERENCE = File.expand_path("../../REFERENCE.md", __dir__)
    CHARS = [*"a".."z", *"A".."Z", *"0".."9", *"!$%&*+=?@^~".chars].freeze
    USAGE = <<~TEXT
      tempera render FILE [-o DIR] [--density 1,2] [--scale N] [--json] [--strict]
                                                             write SVGs, PNGs, JSON atlases and previews
      tempera show FILE [SPRITE] [--frame N]                         print a pixel sprite as `art` text, or a vector as SVG
      tempera docs                                                   print the DSL reference
      FILE may be - for stdin. Scripts are Ruby and run with your permissions.
    TEXT

    def self.run(argv) = new.run(argv)

    def run(argv)
      opts = { out: "out", frame: 0 }
      args = OptionParser.new(USAGE) do |o|
        o.on("-o", "--out DIR") { opts[:out] = _1 }
        o.on("--density LIST", Array, "vector PNG sizes: 1,2,4 also writes NAME@2x.png and NAME@4x.png") { opts[:density] = _1 }
        o.on("--scale N", Integer, "preview zoom") { opts[:scale] = _1 }
        o.on("--frame N", Integer) { opts[:frame] = _1 }
        o.on("--json") { opts[:json] = true }
        o.on("--strict", "exit 1 on warnings") { opts[:strict] = true }
      end.parse(argv)
      raise Error, "--scale must be 1..64" unless (opts[:scale] || 1).between?(1, 64)

      opts[:density] = (opts[:density] || ["1"]).map { _1[/\A(\d+)x?\z/, 1].to_i }
      raise Error, "--density takes whole numbers 1..16, like 1,2,4" unless opts[:density].all? { _1.between?(1, 16) }

      command, file, name = args
      case command
      when "render" then render(open_script(file), opts)
      when "show" then show(open_script(file), name, opts[:frame])
      when "docs" then puts File.read(REFERENCE)
      else
        puts USAGE
        return command.nil? || command == "help" ? 0 : 1
      end || 0
    rescue Error, OptionParser::ParseError => e
      opts[:json] ? puts(JSON.generate(ok: false, error: e.message)) : warn("error: #{e.message}")
      1
    end

    private

    def open_script(file)
      raise Error, "no script given\n#{USAGE}" unless file

      path = file == "-" ? "(stdin)" : file
      source = file == "-" ? $stdin.read : File.read(file)
      # Keep stray puts/p in a script out of our stdout.
      stdout = $stdout
      $stdout = $stderr
      Eggtempera.load(path, source: source)
    rescue Error
      raise
    rescue SyntaxError, StandardError => e
      line = e.backtrace_locations&.find { _1.path == path }
      raise Error.new("#{e.class}: #{e.message}", site: line && "#{path}:#{line.lineno}")
    ensure
      $stdout = stdout if stdout
    end

    def render(script, opts)
      result = Exporter.new(script, opts[:out], densities: opts[:density].uniq).write(preview_scale: opts[:scale])
      if opts[:json]
        puts JSON.pretty_generate(result)
      else
        result[:sprites].each do |s|
          puts "#{s[:name]}: #{s[:width]}x#{s[:height]}, #{s[:frames]} frame(s), #{s[:colors].size} colors -> #{s[:png] || s[:svg]}#{look(s)}"
        end
        result[:sheets].each { |s| puts "#{s[:kind]} #{s[:name]} -> #{s[:png] || s[:svg]}#{look(s)}" }
        puts "metadata -> #{result[:metadata]}"
        result[:warnings].each { puts "warning: #{_1}" }
      end
      opts[:strict] && result[:warnings].any? ? 1 : 0
    end

    def look(entry) = entry[:preview] && "  (look at #{entry[:preview]})"

    def show(script, name, index)
      sprite = name ? script.find_sprite(name.to_sym) { raise Error, _1 } : script.sprites.values.first
      canvas = sprite.frames.fetch(index) { raise Error, "#{sprite.name} has frames 0..#{sprite.frames.size - 1}" }.canvas
      if sprite.vector
        puts SVG.document(canvas, sprite.width, sprite.height)
        return 0
      end
      colors = canvas.px.uniq - [0]
      raise Error, "#{colors.size} colors is too many to show as text (max #{CHARS.size})" if colors.size > CHARS.size

      key = colors.zip(CHARS).to_h
      names = key.map do |c, char|
        named = script.colors.key(c)
        "#{char.inspect} => #{named ? named.inspect : Color.hex(c).inspect}"
      end
      puts "# #{sprite.name} frame #{index}, #{sprite.width}x#{sprite.height}"
      puts "art 0, 0, <<~ART#{names.map { ", #{_1}" }.join}"
      canvas.px.each_slice(canvas.width) { |row| puts "  #{row.map { |c| key[c] || '.' }.join}" }
      puts "ART"
      0
    end
  end
end
