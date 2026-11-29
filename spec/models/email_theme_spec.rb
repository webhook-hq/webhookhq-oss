require "rails_helper"

# Outlook for Windows drops colours it can't parse, so emails get solid hex colours only.
RSpec.describe EmailTheme do
  it "flattens translucent colours onto the card background" do
    expect(described_class.flatten("color-bg-container" => "#ffffff", "color-text" => "rgba(0, 0, 0, 0.5)", "color-primary" => "#18181b"))
      .to eq("color-bg-container" => "#ffffff", "color-text" => "#808080", "color-primary" => "#18181b")
  end

  it "gives both schemes only solid colours" do
    colours = [ described_class.light, described_class.dark ].flat_map { |theme| theme.select { |key, _| key.start_with?("color-") }.values }

    expect(colours.grep(/rgba?\(/)).to be_empty
  end

  it "sizes the email button like the app's default button, from the theme" do
    expect(described_class.button_metrics(described_class.light))
      .to include(height: 32, line_height: "22px", padding: "4px 15px", font_size: 14, radius: 6)
  end
end
