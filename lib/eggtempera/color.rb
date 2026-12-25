# frozen_string_literal: true

module Eggtempera
  # Colors are integers, 0xRRGGBBAA. 0 is fully transparent.
  module Color
    BUILTIN = {
      pico8: {
        black: "#000000", navy: "#1d2b53", plum: "#7e2553", forest: "#008751",
        brown: "#ab5236", slate: "#5f574f", silver: "#c2c3c7", white: "#fff1e8",
        red: "#ff004d", orange: "#ffa300", yellow: "#ffec27", green: "#00e436",
        blue: "#29adff", lavender: "#83769c", pink: "#ff77a8", peach: "#ffccaa"
      },
      sweetie16: {
        black: "#1a1c2c", purple: "#5d275d", red: "#b13e53", orange: "#ef7d57",
        yellow: "#ffcd75", lime: "#a7f070", green: "#38b764", teal: "#257179",
        navy: "#29366f", blue: "#3b5dc9", sky: "#41a6f6", cyan: "#73eff7",
        white: "#f4f4f4", silver: "#94b0c2", slate: "#566c86", charcoal: "#333c57"
      },
      gameboy: { darkest: "#0f380f", dark: "#306230", light: "#8bac0f", lightest: "#9bbc0f" }
    }.freeze

    module_function

    def parse(hex)
      digits = hex[/\A#(\h{3}|\h{4}|\h{6}|\h{8})\z/, 1] or return
      digits = digits.gsub(/./) { _1 * 2 } if digits.size < 6
      digits += "ff" if digits.size == 6
      value = digits.to_i(16)
      value.nobits?(255) ? 0 : value
    end

    def hex(rgba)
      rgba.allbits?(255) ? format("#%06x", rgba >> 8) : format("#%08x", rgba)
    end

    def channels(rgba) = [rgba >> 24, (rgba >> 16) & 255, (rgba >> 8) & 255, rgba & 255]

    def pack(r, g, b, a) = (r << 24) | (g << 16) | (b << 8) | a

    # Source-over blend.
    def over(dst, src)
      sa = src & 255
      return src if sa == 255 || dst.nobits?(255)
      return dst if sa.zero?

      keep = (dst & 255) * (255 - sa)
      total = sa * 255 + keep
      r, g, b = [24, 16, 8].map do |s|
        (((src >> s) & 255) * sa * 255 + ((dst >> s) & 255) * keep + total / 2) / total
      end
      pack(r, g, b, (total + 127) / 255)
    end

    def fade(rgba, opacity)
      a = ((rgba & 255) * opacity).round
      a.zero? ? 0 : (rgba & ~255) | a
    end

    def mix(a, b, t)
      pack(*channels(a).zip(channels(b)).map { |p, q| (p + (q - p) * t).round })
    end

    # Hue-shifted shadow and highlight: shadows lean blue, highlights lean yellow.
    def ramp(rgba)
      h, s, v = to_hsv(rgba)
      a = rgba & 255
      [from_hsv(toward(h, 250, 14), [s * 1.15, 1].min, v * 0.66, a),
       from_hsv(toward(h, 55, 14), s * 0.7, v + (1 - v) * 0.45, a)]
    end

    def toward(hue, target, amount)
      diff = (target - hue + 180) % 360 - 180
      (hue + diff.clamp(-amount, amount)) % 360
    end

    def to_hsv(rgba)
      r, g, b = channels(rgba).first(3).map { _1 / 255.0 }
      max = [r, g, b].max
      d = max - [r, g, b].min
      h = if d.zero? then 0
          elsif max == r then 60 * (((g - b) / d) % 6)
          elsif max == g then 60 * ((b - r) / d + 2)
          else 60 * ((r - g) / d + 4)
          end
      [h, max.zero? ? 0 : d / max, max]
    end

    def from_hsv(h, s, v, a)
      rgb = [5, 3, 1].map do |n|
        k = (n + h / 60.0) % 6
        ((v - v * s * [k, 4 - k, 1].min.clamp(0, 1)) * 255).round
      end
      pack(*rgb, a)
    end
  end
end
