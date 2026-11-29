require "rails_helper"

RSpec.describe EventsHelper do
  let(:event) { build(:event, http_method: "POST", path: "orders", query_string: "shop=acme", headers: { "Host" => "in.example", "X-Shop" => "acme" }) }

  it "turns an event into a curl command that resends it" do
    expect(helper.event_as_curl(event, "https://in.webhookhq.dev/acme")).to eq(<<~CURL.chomp)
      curl -X POST https://in.webhookhq.dev/acme/orders\\?shop\\=acme \\
        -H X-Shop:\\ acme \\
        --data-binary \\{\\"type\\":\\"invoice.paid\\",\\"amount\\":4900\\}
    CURL
  end

  it "turns an event into a fetch call that resends it" do
    fetch = helper.event_as_fetch(event, "https://in.webhookhq.dev/acme")

    expect(fetch.lines.map(&:strip)).to eq([ 'await fetch("https://in.webhookhq.dev/acme/orders?shop=acme", {', 'method: "POST",', "headers: {",
                                             '"X-Shop": "acme"', "},", 'body: "{\\"type\\":\\"invoice.paid\\",\\"amount\\":4900}"', "})" ])
  end

  it "shows short times in the event list" do
    expect([ 5.seconds, 2.minutes, 3.hours ].map { |ago| helper.short_time_ago(ago.ago) }).to eq([ "now", "2 min", "3 h" ])
  end

  it "highlights JSON keys, strings, numbers and literals" do
    expect(helper.highlight_json(%({\n  "amount": 4900,\n  "paid": true\n}))).to include(
      '<span class="wh-json-key">&quot;amount&quot;</span>', '<span class="wh-json-number">4900</span>', '<span class="wh-json-literal">true</span>'
    )
  end

  it "escapes HTML inside JSON strings" do
    expect(helper.highlight_json(%({"note": "<script>"}))).to include("&lt;script&gt;")
  end

  it "colours XML tags, attributes, values and comments, escaping everything" do
    expect(helper.pretty_xml(XmlBody.new(%(<!--n--><a id="1">x &lt;script&gt;</a>)))).to eq(
      %(<span class="wh-xml-comment">&lt;!--n--&gt;</span>\n<span class="wh-xml-tag">&lt;a</span> <span class="wh-xml-attr">id</span>=) +
      %(<span class="wh-xml-value">&quot;1&quot;</span><span class="wh-xml-tag">&gt;</span>x &amp;lt;script&amp;gt;<span class="wh-xml-tag">&lt;/a&gt;</span>)
    )
  end

  it "lays out XML without colour past the highlight limit" do
    html = helper.pretty_xml(XmlBody.new("<a>#{"x" * EventsHelper::HIGHLIGHT_LIMIT}</a>"))

    expect([ html.include?("<span"), html.start_with?("&lt;a&gt;x") ]).to eq [ false, true ]
  end

  it "titles events by their type, else their short id" do
    untyped = build(:event, id: "6f1c9a2b-0000-4000-8000-000000000000")

    expect([ helper.event_title(build(:event, event_type: "invoice.paid")), helper.event_title(untyped) ]).to eq([ "invoice.paid", "6f1c9a2" ])
  end
end
