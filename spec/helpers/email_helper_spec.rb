require "rails_helper"

RSpec.describe EmailHelper do
  it "leaves out facts without a value and sets the mono ones in the code font" do
    html = helper.email_facts([ [ "Destination", "Analytics" ], [ "Host", "analytics.acme.dev", { mono: true } ], [ "Last failure", nil ] ])

    expect(html).to include("Analytics", 'class="email-facts-value email-mono"').and(exclude("Last failure"))
  end

  it "lines up the values of text facts" do
    expect(helper.text_facts([ [ "Destination", "Analytics" ], [ "Host", "analytics.acme.dev" ] ])).to eq("Destination  Analytics\nHost         analytics.acme.dev")
  end

  it "refuses a callout tone that has no meaning" do
    expect { helper.email_callout(:brand) { "Hi" } }.to raise_error(ArgumentError)
  end

  it "draws the button for Outlook too and repeats its link under it" do
    html = helper.email_button("Open", "https://app.webhookhq.test/x")

    expect(html).to include("v:roundrect", 'href="https://app.webhookhq.test/x"', "Or open this link:", 'class="email-fallback-link"')
  end

  it "falls back to the first paragraph for the preheader, unescaped and cut to a line" do
    text = helper.email_preheader_text("<h1>Hi</h1><p>Acme&#39;s #{"long " * 40}</p>")

    expect(text).to start_with("Acme's long").and(satisfy { |value| value.length <= 140 })
  end
end
