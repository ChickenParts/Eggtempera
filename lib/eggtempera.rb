# frozen_string_literal: true

# Eggtempera: a drawing DSL for agents making game assets, in vectors or pixels.
module Eggtempera
  VERSION = "0.3.0"

  # A mistake in a script. Messages say where it happened and how to fix it.
  class Error < StandardError
    attr_reader :site

    def initialize(message, site: nil)
      @site = site
      super(site ? "#{site}: #{message}" : message)
    end
  end

  def self.suggest(name, candidates)
    hit = DidYouMean::SpellChecker.new(dictionary: candidates.map(&:to_s)).correct(name.to_s).first
    hit ? " Did you mean #{hit}?" : ""
  end

  # Evaluate a script file (or source string) and return its Script.
  def self.load(path, source: File.read(path)) = Script.new(path).run(source)
end

require "did_you_mean"
require_relative "eggtempera/color"
require_relative "eggtempera/canvas"
require_relative "eggtempera/png"
require_relative "eggtempera/font"
require_relative "eggtempera/verbs"
require_relative "eggtempera/drawing"
require_relative "eggtempera/painter"
require_relative "eggtempera/svg"
require_relative "eggtempera/path"
require_relative "eggtempera/typeface"
require_relative "eggtempera/vector_painter"
require_relative "eggtempera/font_sheet"
require_relative "eggtempera/script"
require_relative "eggtempera/json5"
require_relative "eggtempera/exporter"
require_relative "eggtempera/preview"
