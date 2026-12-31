# frozen_string_literal: true

require_relative "lib/eggtempera"

Gem::Specification.new do |s|
  s.name = "eggtempera"
  s.version = Eggtempera::VERSION
  s.summary = "A vector and pixel-art drawing DSL for agents making game assets"
  s.description = <<~TEXT
    A Ruby DSL that lets agents (and people) draw game assets: high-resolution vector art as SVG and PNG, and pixel art as
    PNG. Includes animations, palette swaps, sprite sheets, seamless tiles, font sheets, JSON metadata, and previews with
    rulers. The `tempera` command renders scripts and prints the DSL reference. No gem dependencies; PNGs of vectors and
    text in font files need rsvg-convert.
  TEXT
  s.authors = ["Bryce Lanham"]
  s.homepage = "https://github.com/ChickenParts/Eggtempera"
  s.license = "NCSA"
  s.metadata = {
    "source_code_uri" => s.homepage,
    "bug_tracker_uri" => "#{s.homepage}/issues",
    "changelog_uri" => "#{s.homepage}/blob/metachicken/CHANGELOG.md",
    "documentation_uri" => "#{s.homepage}/blob/metachicken/REFERENCE.md",
    "allowed_push_host" => "https://rubygems.org",
    "rubygems_mfa_required" => "true"
  }
  s.required_ruby_version = ">= 3.2"
  s.files = Dir["lib/**/*.rb", "exe/*", "examples/**/*.rb", "*.md", "LICENSE"]
  s.bindir = "exe"
  s.executables = ["tempera"]
end
