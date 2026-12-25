# frozen_string_literal: true

# Daub: a drawing DSL for agents making game assets, in vectors or pixels.
module Daub
  VERSION = "0.1.0"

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
require_relative "daub/color"
require_relative "daub/canvas"
require_relative "daub/png"
require_relative "daub/font"
require_relative "daub/verbs"
require_relative "daub/drawing"
require_relative "daub/painter"
require_relative "daub/svg"
require_relative "daub/path"
require_relative "daub/vector_painter"
require_relative "daub/script"
require_relative "daub/exporter"
require_relative "daub/preview"
