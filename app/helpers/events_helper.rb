# Showing received webhooks.
module EventsHelper
  HIGHLIGHT_LIMIT = 200.kilobytes

  # Public: Names an event for lists and headings: its type, else its short id.
  #
  # event - The Event to name.
  #
  # Examples
  #
  #   event_title(event)
  #   # => "invoice.paid"
  #
  # Returns the title String.
  def event_title(event) = event.event_type.presence || event.short_id

  def event_typed?(event) = event.event_type.present?

  # Public: Highlights pretty JSON by wrapping keys, strings, numbers and literals in spans for
  # colour (wh-json-key, -string, -number, -literal). Every piece is HTML-escaped.
  #
  # text - The pretty-printed JSON String.
  #
  # Examples
  #
  #   highlight_json('{"paid": true}')
  #   # => "{<span class=\"wh-json-key\">&quot;paid&quot;</span>: <span class=\"wh-json-literal\">true</span>}"
  #
  # Returns the highlighted HTML as an ActiveSupport::SafeBuffer, or the text unchanged when
  # it's over HIGHLIGHT_LIMIT.
  def highlight_json(text)
    return text if text.bytesize > HIGHLIGHT_LIMIT

    scanner = StringScanner.new(text)
    html = +""
    until scanner.eos?
      if (string = scanner.scan(/"(?:\\.|[^"\\])*"/))
        html << json_token(scanner.check(/\s*:/) ? "key" : "string", string)
      elsif (number = scanner.scan(/-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/))
        html << json_token("number", number)
      elsif (literal = scanner.scan(/true|false|null/))
        html << json_token("literal", literal)
      else
        html << ERB::Util.html_escape(scanner.getch)
      end
    end
    html.html_safe # rubocop:disable Rails/OutputSafety
  end

  # Public: Writes a readable XML body indented (XmlBody#pretty_lines), its tags, attribute
  # names and values, comments and CDATA wrapped in spans for colour (wh-xml-tag, -attr, -value,
  # -comment, -cdata). Every piece is HTML-escaped.
  #
  # xml - The readable XmlBody.
  #
  # Examples
  #
  #   pretty_xml(XmlBody.new("<a>hi</a>"))
  #   # => "<span class=\"wh-xml-tag\">&lt;a</span><span class=\"wh-xml-tag\">&gt;</span>hi..."
  #
  # Returns the HTML as an ActiveSupport::SafeBuffer, without spans when the body is over
  # HIGHLIGHT_LIMIT.
  def pretty_xml(xml)
    highlight = xml.bytesize <= HIGHLIGHT_LIMIT
    html = xml.pretty_lines.map do |tokens|
      tokens.map do |kind, text|
        escaped = ERB::Util.html_escape(text)
        highlight && kind && kind != :text ? %(<span class="wh-xml-#{kind == :declaration ? "comment" : kind}">#{escaped}</span>) : escaped
      end.join
    end
    html.join("\n").html_safe # rubocop:disable Rails/OutputSafety
  end

  # Public: Says why an XML body is shown as sent rather than formatted.
  #
  # xml - The XmlBody that couldn't be read.
  #
  # Returns the note String.
  def xml_problem_note(xml)
    case xml.problem
    when :too_large then "This XML body is over #{number_to_human_size(XmlBody::MAX_BYTES)}, so it isn't formatted. Raw shows it as sent."
    when :doctype then "This XML has a DOCTYPE, which WebhookHQ doesn't process, so it isn't formatted. Raw shows it as sent."
    else "This body isn't valid XML, so it isn't formatted. Raw shows it as sent."
    end
  end

  def json_token(kind, text) = %(<span class="wh-json-#{kind}">#{ERB::Util.html_escape(text)}</span>)

  # Public: Writes the request as a curl command, to resend it from a terminal.
  #
  # event - The Event to resend.
  # url   - The String URL to send it to; the event's path and query are appended.
  #
  # Examples
  #
  #   event_as_curl(event, "http://localhost:3000/webhooks")
  #   # => "curl -X POST http://localhost:3000/webhooks \\\n  -H Content-Type:\\ application/json ..."
  #
  # Returns the command String, one option per line.
  def event_as_curl(event, url)
    parts = [ "curl -X #{event.http_method} #{Shellwords.escape(resend_url(event, url))}" ]
    parts += resend_headers(event).map { |name, value| "-H #{Shellwords.escape("#{name}: #{value}")}" }
    parts << "--data-binary #{Shellwords.escape(event.body_text)}" if event.body_text.present?
    parts.join(" \\\n  ")
  end

  # Public: Writes the request as a JavaScript fetch call. Strings are JSON-encoded, which is
  # valid JavaScript whatever the body contains. Binary bodies can't be pasted, so they're left
  # out with a note.
  #
  # event - The Event to resend.
  # url   - The String URL to send it to; the event's path and query are appended.
  #
  # Returns the JavaScript String.
  def event_as_fetch(event, url)
    options = [ "method: #{event.http_method.to_json}" ]
    headers = resend_headers(event)
    options << "headers: #{JSON.pretty_generate(headers).gsub("\n", "\n  ")}" if headers.any?
    if event.body_text.present? then options << "body: #{event.body_text.to_json}"
    elsif event.body.present? then options << "// body: binary (#{event_size(event.body_size)}), not included"
    end
    "await fetch(#{resend_url(event, url).to_json}, {\n  #{options.join(",\n  ")}\n})"
  end

  def resend_url(event, url)
    target = [ url, event.path.presence ].compact.join("/")
    event.query_string.present? ? "#{target}?#{event.query_string}" : target
  end

  # Public: Picks the headers worth sending again: hop-by-hop and proxy headers, which clients
  # set themselves, and the masked endpoint secret are left out.
  #
  # event - The Event whose headers are resent.
  #
  # Returns a Hash of header name String to value String.
  def resend_headers(event)
    skip = %w[Host Content-Length Connection Accept-Encoding Version]
    event.headers.reject { |name, value| skip.include?(name) || name.start_with?("X-Forwarded", "Cf-") || value == "[verified]" }
  end

  def event_size(bytes) = bytes.zero? ? "empty" : number_to_human_size(bytes, precision: 2).sub(" Bytes", " B")

  # Public: Formats how long ago something happened, short enough for the event list: "now",
  # seconds, minutes, hours, then the date.
  #
  # time - The Time it happened.
  #
  # Examples
  #
  #   short_time_ago(45.seconds.ago) # => "45 s"
  #   short_time_ago(4.minutes.ago)  # => "4 min"
  #   short_time_ago(2.hours.ago)    # => "2 h"
  #
  # Returns the String.
  def short_time_ago(time)
    seconds = (Time.current - time).to_i
    if seconds < 10 then "now"
    elsif seconds < 60 then "#{seconds} s"
    elsif seconds < 3600 then "#{seconds / 60} min"
    elsif seconds < 86_400 then "#{seconds / 3600} h"
    else l(time.to_date, format: :short)
    end
  end

  def event_query_params(event) = Rack::Utils.parse_query(event.query_string)

  # Public: Builds the Export menu: the events the filters show, as CSV or JSON.
  #
  # endpoint - The Endpoint whose events are exported.
  # filters  - The Hash of event list filters, carried into the export URLs.
  #
  # Returns an Array of menu item Hashes (key, label, href).
  def event_export_items(endpoint, filters)
    %w[csv json].map do |format|
      url = organization_workspace_endpoint_events_export_url(organization_slug: current_organization, workspace_slug: current_workspace,
                                                              endpoint_slug: endpoint, format:, **filters.symbolize_keys)
      { key: format, label: "Download #{format.upcase}#{" (filtered)" if filters.any?}", href: url }
    end
  end
end
