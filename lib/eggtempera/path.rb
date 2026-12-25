# frozen_string_literal: true

module Eggtempera
  # Reads SVG path data to validate it and trace points along it for bounds.
  class Path
    COUNTS = { "M" => 2, "L" => 2, "H" => 1, "V" => 1, "C" => 6, "S" => 4, "Q" => 4, "T" => 2, "A" => 7, "Z" => 0 }.freeze
    NUMBER = /[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/

    # Points on the curve. Raises ArgumentError if the data is malformed.
    def self.trace(data) = new(data).trace

    def self.bezier(points, steps = 12)
      (1..steps).map do |i|
        t = i.fdiv(steps)
        level = points
        level = level.each_cons(2).map { |(ax, ay), (bx, by)| [ax + (bx - ax) * t, ay + (by - ay) * t] } while level.size > 1
        level.first
      end
    end

    def initialize(data) = @data = data

    def trace
      junk = @data.gsub(NUMBER, "").gsub(/[MLHVCSQTAZ\s,]/i, "")
      raise ArgumentError, "unexpected #{junk[0].inspect}" unless junk.empty?
      raise ArgumentError, "must start with M" unless @data.match?(/\A\s*m/i)

      @out = []
      @at = @start = [0, 0]
      @data.scan(/([a-z])([^a-df-z]*)/i) { |command, rest| segment(command, rest.scan(NUMBER).map(&:to_f)) }
      @out
    end

    private

    def segment(command, numbers)
      kind = command.upcase
      need = COUNTS[kind]
      ok = need.zero? ? numbers.empty? : numbers.any? && (numbers.size % need).zero?
      raise ArgumentError, "#{command} takes #{need} numbers, got #{numbers.size}" unless ok
      return @at = @start if kind == "Z"

      numbers.each_slice(need).with_index do |n, i|
        step(kind == "M" && i.positive? ? "L" : kind, n, command != kind)
      end
    end

    def step(kind, n, relative)
      x, y = @at
      ox, oy = relative ? @at : [0, 0]
      pts = %w[H V A].include?(kind) ? [] : n.each_slice(2).map { |px, py| [px + ox, py + oy] }
      # S and T continue smoothly from the last control point.
      mirrored = @control && @last == { "S" => "C", "T" => "Q" }[kind] ? [2 * x - @control[0], 2 * y - @control[1]] : @at
      control = nil
      case kind
      when "H" then pts = [[n[0] + ox, y]]
      when "V" then pts = [[x, n[0] + oy]]
      when "A" then pts = [[n[5] + ox, n[6] + oy]] # end point only
      when "S", "T" then pts.unshift(mirrored)
      end
      if %w[C S Q T].include?(kind)
        control = pts[-2]
        @out.concat(Path.bezier([@at, *pts]))
      else
        @out << pts.last
      end
      @at = pts.last
      @start = @at if kind == "M"
      @control = control
      @last = { "S" => "C", "T" => "Q" }.fetch(kind, kind)
    end
  end
end
