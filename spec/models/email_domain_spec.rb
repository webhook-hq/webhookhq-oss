require "rails_helper"

RSpec.describe EmailDomain do
  it "tells company domains from personal email providers" do
    expect(%w[acme.com gmail.com outlook.com].map { |d| described_class.company?(d) }).to eq([ true, false, false ])
  end
end
