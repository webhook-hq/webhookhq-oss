# Building blocks for emails (layouts/mailer.html.erb and .text.erb). Styles come from the
# layout's <style> block, inlined when sending (config/initializers/premailer.rb). Each block has
# an HTML helper (email_*) and, where the text version needs the same structure, a text one
# (text_*), so both parts say the same things in the same order.
module EmailHelper
  # Text that pads the preheader, so mail apps don't fill the inbox preview with the email's
  # first lines after it (a zero-width non-joiner and a non-breaking space, repeated).
  PREHEADER_PADDING = ("&zwnj;&nbsp;" * 90).html_safe.freeze

  # Public: Sets what the layout shows around the email: the eyebrow above the heading, why the
  # person got it, a settings link in the footer and the inbox preview text. Call it once at the
  # top of both the HTML and the text template.
  #
  # eyebrow   - The String kind of email, shown in capitals above the heading: "Account",
  #             "Security", "Delivery", "Team" or "Export".
  # reason    - The String sentence saying why this person got it (default: they have an
  #             account).
  # settings  - An Array of the label and URL of the settings page the email is about (optional).
  # preheader - The String shown after the subject in the inbox (default: the first paragraph).
  #
  # Examples
  #
  #   <% email_meta eyebrow: "Delivery", reason: "You're an owner of Acme.",
  #                 settings: [ "Endpoint settings", @endpoint_url ] %>
  #
  # Returns nothing.
  def email_meta(eyebrow:, reason: nil, settings: nil, preheader: nil)
    @email_meta = { eyebrow:, reason:, settings:, preheader: }
    nil
  end

  # Public: Reads one value set with email_meta, for the layouts.
  #
  # key - The Symbol: :eyebrow, :reason, :settings or :preheader.
  #
  # Returns the value, or nil when the template didn't set it.
  def email_meta_value(key) = (@email_meta || {})[key]

  # Public: Says why the person got the email, for the footer.
  #
  # Returns the String.
  def email_reason = email_meta_value(:reason) || "You're getting this because you have a WebhookHQ account."

  # Public: Builds the hidden inbox preview text: the template's preheader, else the text of the
  # email's first paragraph, cut to about one line of an inbox.
  #
  # body - The rendered HTML String of the email's content.
  #
  # Returns the String, or nil when there's nothing to show.
  def email_preheader_text(body)
    text = email_meta_value(:preheader) || strip_tags(body.to_s[%r{<p[^>]*>(.*?)</p>}m, 1].to_s)
    text = CGI.unescapeHTML(text).squish
    text.truncate(140, separator: " ") if text.present?
  end

  # Public: Renders the call to action as a button that survives mail apps' styling: a table
  # cell with a link, drawn as a VML shape in Outlook for Windows (which ignores padding on
  # links), full width on phones, followed by the URL in plain text for apps that block buttons.
  #
  # label    - The String on the button.
  # url      - The String URL it links to.
  # fallback - Whether to show "Or open this link" with the URL under it (default: true).
  #
  # Returns the button's HTML as an ActiveSupport::SafeBuffer.
  def email_button(label, url, fallback: true)
    theme = email_theme
    size = EmailTheme.button_metrics(theme)
    width = [ (label.length * size[:width_per_char]) + 32, 96 ].max
    vml = <<~VML.squish
      <!--[if mso]><v:roundrect xmlns:v="urn:schemas-microsoft-com:vml" xmlns:w="urn:schemas-microsoft-com:office:word"
      href="#{ERB::Util.html_escape(url)}" style="height:#{size[:height]}px;v-text-anchor:middle;width:#{width}px;" arcsize="#{(100.0 * size[:radius] / size[:height]).round}%" stroke="f"
      fillcolor="#{theme["color-primary"]}"><w:anchorlock/><center style="color:#{theme["color-bg-base"]};font-family:'Segoe UI',Arial,sans-serif;font-size:#{size[:font_size]}px;font-weight:400;">#{ERB::Util.html_escape(label)}</center></v:roundrect><![endif]-->
    VML
    button = tag.table(role: "presentation", class: "email-button-table", cellpadding: 0, cellspacing: 0, border: 0) do
      tag.tr do
        tag.td(class: "email-button-cell", align: "center", bgcolor: theme["color-primary"]) do
          safe_join([ vml.html_safe, "<!--[if !mso]><!-->".html_safe, link_to(label, url, class: "email-button"), "<!--<![endif]-->".html_safe ])
        end
      end
    end
    return button unless fallback

    button + tag.p(class: "email-fallback") { safe_join([ "Or open this link: ", link_to(url, url, class: "email-fallback-link") ]) }
  end

  # Public: Renders label and value rows, for the facts an email is about (a destination,
  # a changed email address). Rows whose value is nil are left out.
  #
  # rows - An Array of [label, value] or [label, value, { mono: true }] Arrays; value is a String
  #        (escaped) or safe HTML; mono sets it in the monospace font, for ids, hosts and codes.
  #
  # Examples
  #
  #   email_facts([ [ "Destination", "Analytics" ], [ "Host", "analytics.acme.dev", { mono: true } ] ])
  #
  # Returns the table's HTML as an ActiveSupport::SafeBuffer, or nil without rows.
  def email_facts(rows)
    rows = email_rows(rows)
    return if rows.empty?

    tag.table(role: "presentation", class: "email-facts", width: "100%", cellpadding: 0, cellspacing: 0, border: 0) do
      safe_join(rows.each_with_index.map do |(label, value, options), index|
        edge = index.zero? ? " email-facts-first" : ""
        tag.tr do
          tag.td(label, class: "email-facts-label#{edge}", width: "38%", valign: "top") +
            tag.td(value, class: "email-facts-value#{edge}#{" email-mono" if options[:mono]}", valign: "top")
        end
      end)
    end
  end

  # Public: Writes label and value rows for a text email, labels padded so the values line up.
  #
  # rows - The same Array as email_facts takes.
  #
  # Examples
  #
  #   text_facts([ [ "Destination", "Analytics" ], [ "Host", "analytics.acme.dev" ] ])
  #   # => "Destination  Analytics\nHost         analytics.acme.dev"
  #
  # Returns the String.
  def text_facts(rows)
    rows = email_rows(rows)
    width = rows.map { |label, _| label.length }.max.to_i + 2
    rows.map { |label, value, _| "#{label.ljust(width)}#{strip_tags(value.to_s)}" }.join("\n")
  end

  # Public: Renders a notice that stands out from the text: neutral for something to know,
  # warning for something to act on, ok for something that's working again. The colours are
  # the status colours, used only for what they mean.
  #
  # tone  - The Symbol :neutral, :warning or :ok (default: :neutral).
  # block - The content, usually a sentence or two.
  #
  # Examples
  #
  #   <%= email_callout(:warning) do %>Deliveries to Analytics are paused.<% end %>
  #
  # Returns the notice's HTML as an ActiveSupport::SafeBuffer.
  def email_callout(tone = :neutral, &block)
    tone = tone.to_sym
    raise ArgumentError, "unknown tone #{tone}" unless %i[neutral warning ok].include?(tone)

    tag.table(role: "presentation", class: "email-callout email-callout-#{tone}", width: "100%", cellpadding: 0, cellspacing: 0, border: 0) do
      tag.tr { tag.td(capture(&block), class: "email-callout-cell email-callout-cell-#{tone}") }
    end
  end

  # Public: Builds the absolute URL of a file in public/email, on the app host (mail apps fetch
  # images later, outside any request).
  #
  # file - The String file name in public/email.
  #
  # Examples
  #
  #   email_asset_url("logo.png")
  #   # => "https://app.webhookhq.test/email/logo.png"
  #
  # Returns the URL String.
  def email_asset_url(file) = "#{app_root_url.chomp("/")}/email/#{file}"

  def email_theme = EmailTheme.light
  def email_dark_theme = EmailTheme.dark

  private

  def email_rows(rows)
    rows.filter_map do |label, value, options|
      [ label, value, options || {} ] unless value.nil?
    end
  end
end
