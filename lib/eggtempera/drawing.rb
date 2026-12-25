# frozen_string_literal: true

module Eggtempera
  # `play` is the direction of the frame's whole tag.
  Frame = Struct.new(:canvas, :tag, :ms, :play)
  PLAY = %i[forward reverse pingpong].freeze
  Sprite = Struct.new(:name, :width, :height, :origin, :frames, :tile, :vector, :px_per_unit, :meta, keyword_init: true) do
    # [[tag, first, last], ...]; the direction is frames[first].play
    def tags
      frames.each_index.chunk_while { |a, b| frames[a].tag == frames[b].tag }
            .map { |run| [frames[run.first].tag, run.first, run.last] }
            .select(&:first)
    end
  end

  # What pixel and vector drawing blocks have in common: frames, parts, checks.
  class Drawing
    include Verbs

    # What people type when they mean something else.
    ALIASES = {
      triangle: "polygon", rounded_rect: "rect with radius:", rectangle: "rect", oval: "ellipse", dot: "circle",
      translate: "at", move: "at", offset: "at", group: "layer", flip: "mirror", glow: "shadow color, dx: 0, dy: 0",
      bezier: "path or curve", spline: "curve", gradient: "linear(...) or radial(...) as the color", clip: "inside",
      mask: "inside", stroke: "outline", fill: "a shape's color", use: "stamp"
    }.freeze

    VALUES = %i[width height wave rand].freeze

    def self.verbs = superclass.respond_to?(:verbs) ? superclass.verbs.merge(super) : super

    attr_reader :width, :height

    def initialize(script, name, width, height, fps:, tile: false)
      @script = script
      @name = name
      @width = width
      @height = height
      @fps = fps
      @tile = tile
      @frames = []
      @rng = Random.new(Zlib.crc32(name.to_s))
      @canvas = blank
    end

    def paint_sprite(&block)
      stage.instance_exec(&block)
      if @late
        script.note("#{@late.site}: #{@late.name} after the last frame block of #{@name.inspect} has no effect. " \
                    "Move it inside the block, or before it to draw under every frame")
      end
      if @frames.empty?
        end_frame
        @frames << Frame.new(@canvas, nil, ms(@fps), :forward)
      end
      @frames
    end

    verb "bleed { ... }", def bleed(&block)
      outer = @bleed
      @bleed = true
      stage.instance_exec(&block)
    ensure
      @bleed = outer
    end

    # --- animation ---

    verb "frames(tag, count, fps: nil, play: :forward) { |i, t| ... }", def frames(tag, count, fps: nil, play: :forward, &block)
      fail!("frames: play must be one of #{PLAY.map(&:inspect).join(' ')}, got #{play.inspect}") unless PLAY.include?(play)
      add_frames(tag, size(count, 256), fps, play, &block)
    end

    verb "frame(tag, fps: nil) { ... }", def frame(tag, fps: nil, &block)
      add_frames(tag, 1, fps, :forward, &block)
    end

    def rand(...) = @rng.rand(...)

    private

    attr_reader :script

    def unknown(name, *args, **opts, &block)
      if (body = script.parts[name])
        return track(name) do
          check_call(part_usage(name, body), body.parameters(lambda: true), args, opts, block)
          call_part(name, body, args, opts)
        end
      end
      known = self.class.verbs.keys + self.class::VALUES + COLOR_WORDS + script.parts.keys
      hint_for = ALIASES[name] unless name == :gradient && is_a?(Painter)
      hint = +""
      hint << " #{name} is not available inside a drawing; share drawing code with `part`." if script.stage.respond_to?(name)
      other = [Painter, VectorPainter].find { _1 != self.class && _1.verbs.key?(name) }
      hint << " `#{name}` only works in #{other == Painter ? 'pixel drawings (sprite, tile)' : 'vector drawings'}." if other && !hint_for
      fail!("unknown verb or variable `#{name}`.#{hint_for ? " Use #{hint_for}." : Eggtempera.suggest(name, known)}#{hint} Known: #{known.join(' ')}")
    end

    # As a method, so a lone array argument isn't spread over the parameters.
    def call_part(name, body, args, opts)
      entry = :"part #{name}"
      stage.define_singleton_method(entry, &body) unless stage.singleton_class.method_defined?(entry)
      stage.public_send(entry, *args, **opts)
    end

    def part_usage(name, body)
      words = body.parameters(lambda: true).map do |kind, word|
        { req: word, opt: "#{word} = ...", rest: "*#{word}", keyreq: "#{word}:", key: "#{word}: ...", keyrest: "**#{word}" }[kind]
      end
      "#{name} #{words.compact.join(', ')}".strip
    end

    def finish_call(call)
      @late ||= call if calls.empty? && @frames.any? && !%i[frames frame].include?(call.name)
    end

    def begin_frame = nil
    def end_frame = nil

    # Warn if this line never succeeds in the sprite (one good frame is enough).
    def expect(ok, problem) = script.expect(@name, trace, calls.last.name, problem, ok)

    def ms(fps)
      fail!("fps must be a positive number, got #{fps.inspect}") unless fps.is_a?(Numeric) && fps.positive?
      (1000.0 / fps).round
    end

    def add_frames(tag, count, fps, play, &block)
      fail!("#{calls.last.name}: must be directly inside the sprite block") if calls.size > 1
      fail!("#{calls.last.name}: tag must be a symbol, got #{tag.inspect}") unless tag.is_a?(Symbol)
      fail!("#{calls.last.name}: tag #{tag.inspect} is already used in this sprite") if @frames.any? { _1.tag == tag }
      @late = nil
      base = @canvas
      count.times do |i|
        @canvas = base.copy
        begin_frame
        stage.instance_exec(i, i.fdiv(count), &block)
        end_frame
        @frames << Frame.new(@canvas, tag, ms(fps || @fps), play)
      end
    ensure
      @canvas = base if base
    end
  end
end
