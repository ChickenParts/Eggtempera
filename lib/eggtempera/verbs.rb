# frozen_string_literal: true

module Eggtempera
  # `self` inside script code. It only passes the DSL's own words on, so internal
  # helpers and instance variables of the painters stay out of a script's reach.
  class Stage
    def initialize(target) = @__target = target
    def rand(...) = @__target.perform(:rand, ...)

    private

    def method_missing(name, ...) = @__target.perform(name, ...)
    def respond_to_missing?(name, _all = false) = @__target.class.word?(name)
  end

  # Shared by Script and Painter: declares DSL verbs with a usage string, checks
  # every call against its signature, and resolves colors.
  module Verbs
    Call = Struct.new(:name, :site, :drawn, :clipped)

    def self.included(base) = base.extend(ClassMethods)

    COLOR_WORDS = %i[lighten darken mix alpha].freeze

    module ClassMethods
      def word?(name) = verbs.key?(name) || COLOR_WORDS.include?(name) || (const_defined?(:VALUES) && self::VALUES.include?(name))

      def own_verbs = (@own_verbs ||= {})
      def verbs = own_verbs

      # verb "rect x, y, w, h", def rect(x, y, w, h) ... end
      def verb(usage, name)
        impl = instance_method(name)
        params = impl.parameters
        own_verbs[name] = usage
        remove_method(name)
        define_method(name) do |*args, **opts, &block|
          track(name) do
            check_call(usage, params, args, opts, block)
            impl.bind_call(self, *args, **opts, &block)
          end
        end
      end
    end

    # --- color helpers, usable anywhere a color is ---

    def lighten(color, amount = 0.2) = derive(color) { Color.mix(_1, _1 | 0xffffff00, amount) }
    def darken(color, amount = 0.2) = derive(color) { Color.mix(_1, _1 & 255, amount) }
    def mix(a, b, amount = 0.5) = derive(a, b) { |x, y| Color.mix(x, y, amount) }
    def alpha(color, opacity) = derive(color) { Color.fade(_1, opacity) }

    def stage = (@stage ||= Stage.new(self))
    def perform(name, ...) = self.class.word?(name) ? public_send(name, ...) : unknown(name, ...)

    private

    # Remember how a color was made, so palette swaps can remake it.
    def derive(*colors, &make)
      from = colors.map { rgba(_1) }
      result = make.call(*from)
      script.derived[result] = [from, make] unless from.include?(result)
      Color.hex(result)
    end

    # A recolor hash as colors, extended to shades derived from the swapped ones.
    def swaps(recolor)
      map = recolor.to_h { |from, to| [rgba(from), rgba(to)] }
      script.derived.each do |result, (from, make)|
        map[result] = make.call(*from.map { map.fetch(_1, _1) }) if !map.key?(result) && from.any? { map.key?(_1) }
      end
      map
    end

    def usage = (text = self.class.verbs[calls.last&.name]) ? "\n  usage: #{text}" : ""

    def calls = (@calls ||= [])

    def track(name)
      calls.push(Call.new(name, site, 0, 0))
      yield
    ensure
      finish_call(calls.pop)
    end

    def finish_call(_call) = nil

    def site
      loc = caller_locations.find { script.files.include?(_1.path) }
      loc && "#{loc.path}:#{loc.lineno}"
    end

    # The site, plus the call sites of any parts we are inside.
    def trace(here = site)
      outer = calls.select { script.parts.key?(_1.name) }.map(&:site).uniq - [here]
      outer.empty? ? here : "#{here} (via #{outer.reverse.join(', ')})"
    end

    def fail!(message) = raise(Error.new(message, site: trace))

    def check_call(usage, params, args, opts, block)
      kinds = params.group_by(&:first).transform_values { |list| list.map(&:last) }
      min = kinds.fetch(:req, []).size
      max = kinds.key?(:rest) ? Float::INFINITY : min + kinds.fetch(:opt, []).size
      known = kinds.fetch(:key, []) + kinds.fetch(:keyreq, [])
      missing = kinds.fetch(:keyreq, []) - opts.keys
      extra = kinds.key?(:keyrest) ? [] : opts.keys - known

      problem =
        if args.size < min then "missing arguments (got #{args.size}, need #{min})"
        elsif args.size > max then "too many arguments (got #{args.size}, max #{max})"
        elsif extra.any? then "unknown option #{extra.first.inspect}.#{option_hint(extra.first, known)}"
        elsif missing.any? then "missing option #{missing.first}:"
        elsif usage.end_with?("... }") && !block then "needs a block"
        end
      fail!("#{calls.last.name}: #{problem}\n  usage: #{usage}") if problem
    end

    def option_hint(name, known)
      guess = { stroke: :outline, outline_width: :width, stroke_width: :width, line_width: :width, thickness: :width, corner: :radius, rx: :radius }[name]
      return " Did you mean #{guess}?" if known.include?(guess)
      return " Use alpha(color, 0.5), or layer(opacity: 0.5) { }" if name == :opacity

      Eggtempera.suggest(name, known)
    end

    def rgba(color)
      case color
      when :clear then 0
      when Symbol
        script.colors[color] || fail!("unknown color #{color.inspect}." \
          "#{Eggtempera.suggest(color, script.colors.keys)} Defined: #{script.colors.empty? ? 'none' : script.colors.keys.map(&:inspect).join(' ')}")
      when String
        Color.parse(color) || fail!("bad color #{color.inspect}. Use \"#rgb\", \"#rrggbb\" or \"#rrggbbaa\"")
      else fail!("expected a color (a palette symbol or \"#rrggbb\"), got #{color.inspect}")
      end
    end

    # Round to pixels, half up, so symmetric floats land symmetrically.
    def int(value)
      ok = value.is_a?(Integer) || (value.is_a?(Numeric) && value.real? && value.finite?)
      fail!("#{calls.last&.name}: expected a number, got #{value.inspect}#{usage}") unless ok
      (value + 0.5).floor
    end

    def ints(*values) = values.map { int(_1) }

    def size(value, max = 4096)
      n = int(value)
      fail!("#{calls.last.name}: size must be 1..#{max}, got #{value}") unless n.between?(1, max)
      n
    end

    def unit(value)
      return value if value.is_a?(Numeric) && value.between?(0, 1)

      fail!("#{calls.last.name}: expected a fraction 0..1, got #{value.inspect}")
    end

    def choose(value, options)
      return value if options.include?(value)

      fail!("#{calls.last.name}: expected one of #{options.map(&:inspect).join(' ')}, got #{value.inspect}")
    end
  end
end
