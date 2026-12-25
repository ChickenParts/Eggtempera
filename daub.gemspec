# frozen_string_literal: true

require_relative "lib/daub"

Gem::Specification.new do |s|
  s.name = "daub"
  s.version = Daub::VERSION
  s.summary = "A vector and pixel-art drawing DSL for agents making game assets"
  s.authors = ["Bryce Lanham"]
  s.required_ruby_version = ">= 3.2"
  s.files = Dir["lib/**/*.rb", "exe/*", "examples/**/*.rb", "*.md"]
  s.bindir = "exe"
  s.executables = ["daub"]
end
