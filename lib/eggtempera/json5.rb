# frozen_string_literal: true

require "json"

module Eggtempera
  # Writes hashes as JSON5: bare keys, trailing commas, short lists on one line.
  module JSON5
    module_function

    def write(value) = "#{render(value, 0)}\n"

    def render(value, depth)
      return JSON.generate(value) unless value.is_a?(Hash) || value.is_a?(Array)

      hash = value.is_a?(Hash)
      open, close = hash ? %w[{ }] : %w[[ ]]
      return open + close if value.empty?

      parts = hash ? value.map { |k, v| "#{key(k)}: #{render(v, depth + 1)}" } : value.map { render(_1, depth + 1) }
      line = parts.join(", ")
      flat = (hash ? value.values : value).none? { _1.is_a?(Hash) || _1.is_a?(Array) }
      return hash ? "{ #{line} }" : "[#{line}]" if flat && line.size < 90

      pad = "  " * (depth + 1)
      "#{open}\n#{parts.map { |p| "#{pad}#{p},\n" }.join}#{'  ' * depth}#{close}"
    end

    def key(name) = name.to_s.match?(/\A[A-Za-z_$][\w$]*\z/) ? name.to_s : JSON.generate(name.to_s)
  end
end
