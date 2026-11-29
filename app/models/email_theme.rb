# Colours, fonts and radii for emails, read from the generated tokens
# (app/javascript/styles/shared/tokens.css, built from theme.json), so emails follow the theme
# editor like the app does. Emails can't use CSS variables, so the layout inlines these values.
#
# Translucent colours (rgba) are flattened onto the scheme's card background, since Outlook for
# Windows drops colours it can't parse and Gmail's dark mode inverts them unpredictably.
#
#   EmailTheme.light["color-primary"] # => "#18181b"
#   EmailTheme.light["color-text"]    # => "#1f1f1f"
module EmailTheme
  TOKENS = Rails.root.join("app/javascript/styles/shared/tokens.css")
  # Geist where the mail app loads web fonts (Apple Mail, iOS Mail, Outlook for Mac; the
  # layout's @font-face, files in public/email), then the system's own sans for Gmail and Outlook.
  FONT = 'Geist, "Geist Variable", -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif'.freeze
  FONT_MONO = '"Geist Mono", "Geist Mono Variable", ui-monospace, SFMono-Regular, Menlo, Consolas, "Courier New", monospace'.freeze
  RGBA = /\Argba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+)\s*)?\)\z/

  module_function

  # Public: Reads the light scheme's tokens, translucent colours flattened onto the card.
  #
  # Returns a Hash of token name (without --wh-) to CSS value String.
  # Public: Works out the email button's box from the theme, so it sizes like the app's default
  # button (.wh-button): --wh-control-height tall, text at --wh-font-size, side padding
  # --wh-padding-content-horizontal less the border, as button.css does. Mail apps size an
  # inline-block link by its padding, not a height, so the height becomes vertical padding.
  #
  # theme - The Hash of tokens (EmailTheme.light or .dark).
  #
  # Examples
  #
  #   EmailTheme.button_metrics(EmailTheme.light)
  #   # => { height: 32, line_height: "22px", padding: "4px 15px", font_size: 14, radius: 6, width_per_char: 9 }
  #
  # Returns a Hash with :height, :font_size and :radius (Integer pixels), :line_height and :padding
  # (CSS Strings), and :width_per_char (an Integer estimate for Outlook's fixed-width button).
  def button_metrics(theme)
    px = ->(name) { theme.fetch(name).to_f }
    height, font_size, border = px.("control-height"), px.("font-size"), px.("line-width")
    line_height = (font_size * theme.fetch("line-height").to_f).round
    block = ((height - (2 * border) - line_height) / 2).floor
    inline = (px.("padding-content-horizontal") - border).round
    { height: height.round, line_height: "#{line_height}px", padding: "#{block}px #{inline}px", font_size: font_size.round,
      radius: px.("border-radius").round, width_per_char: (font_size * 0.6).ceil }
  end

  def light = tokens[:light]

  # Public: Reads the dark scheme's tokens, translucent colours flattened onto the card.
  #
  # Returns a Hash of token name (without --wh-) to CSS value String.
  def dark = tokens[:dark]

  def tokens
    return parse if Rails.env.development? # follow theme edits without a restart

    @tokens ||= parse
  end

  def parse
    css = TOKENS.read
    { light: flatten(block(css, ":root {")), dark: flatten(block(css, ':root[data-color-scheme="dark"] {')) }
  end

  def block(css, opening)
    start = css.index(opening) or raise "#{opening} not found in #{TOKENS}"
    css[start...css.index("}", start)].scan(/--wh-([a-z0-9-]+):\s*([^;]+);/).to_h
  end

  # Public: Composites every rgba() value onto the scheme's card background, as a hex colour.
  #
  # values - The Hash of tokens from one scheme.
  #
  # Examples
  #
  #   EmailTheme.flatten("color-bg-container" => "#ffffff", "color-text" => "rgba(0,0,0,0.5)")
  #   # => { "color-bg-container" => "#ffffff", "color-text" => "#808080" }
  #
  # Returns a new Hash.
  def flatten(values)
    base = hex_rgb(values.fetch("color-bg-container"))
    values.transform_values do |value|
      match = RGBA.match(value.strip) or next value
      rgb, alpha = match.captures.first(3).map(&:to_i), (match[4] || 1).to_f
      "#" + rgb.zip(base).map { |channel, under| format("%02x", (channel * alpha + under * (1 - alpha)).round) }.join
    end
  end

  def hex_rgb(hex)
    digits = hex.delete_prefix("#")
    digits = digits.chars.map { |c| c * 2 }.join if digits.length == 3
    digits.scan(/../).map { |pair| pair.to_i(16) }
  end
end
