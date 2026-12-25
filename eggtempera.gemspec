# frozen_string_literal: true

require_relative "lib/eggtempera"

Gem::Specification.new do |s|
  s.name = "eggtempera"
  s.version = Eggtempera::VERSION
  s.summary = "A vector and pixel-art drawing DSL for agents making game assets"
  s.authors = ["Bryce Lanham"]
  s.license = "NCSA"
  s.required_ruby_version = ">= 3.2"
  s.files = Dir["lib/**/*.rb", "exe/*", "examples/**/*.rb", "*.md", "LICENSE"]
  s.bindir = "exe"
  s.executables = ["tempera"]
end
