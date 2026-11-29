require "rails_helper"

RSpec.describe TimeZones do
  it "groups Rails' city names under one IANA zone" do
    expect(described_class.options).to include([ "(GMT+05:30) Chennai, Kolkata, Mumbai, New Delhi", "Asia/Kolkata" ])
  end

  it "adds a valid zone that has no Rails name" do
    expect(described_class.options(include: "America/Toronto").map(&:last)).to include("America/Toronto")
  end

  it "only accepts IANA names" do
    expect([ "Asia/Kolkata", "Mumbai", "", nil ].map { |zone| described_class.valid?(zone) }).to eq([ true, false, false, false ])
  end
end
