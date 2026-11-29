require "rails_helper"

RSpec.describe Destination do
  let(:endpoint) { create(:endpoint) }

  def errors_on(record, attribute) = record.tap(&:validate).errors[attribute]

  it "needs a full http(s) URL" do
    destination = build(:destination, endpoint:, url: "api.example.com/hooks")

    expect(errors_on(destination, :url)).to include(/full URL/)
  end

  it "refuses local and private addresses" do
    expect(%w[http://localhost:3000/hooks https://10.0.0.4/hooks].map { |url| errors_on(build(:destination, endpoint:, url:), :url).first })
      .to all(include('only reaches public servers'))
  end

  it "forwards an endpoint to as many destinations as it needs" do
    25.times { |i| create(:destination, endpoint:, url: "https://api.example.com/#{i}") }

    expect(build(:destination, endpoint:).valid?).to be(true)
  end

  it "keeps the URL encrypted" do
    destination = create(:destination, endpoint:, url: "https://user:s3cret@api.example.com/hooks")
    stored = described_class.connection.select_value("SELECT url FROM destinations WHERE id = #{described_class.connection.quote(destination.id)}")

    expect(stored).not_to include("s3cret")
  end

  def pairs(*rows) = rows.map { |name, value| { name:, value: } }

  it "takes headers as name and value rows, skipping empty ones" do
    destination = build(:destination, endpoint:, header_pairs: pairs([ "Authorization", "Bearer a:b" ], [ "", "" ], [ " X-Api-Key ", " k3y " ]))

    expect([ destination.valid?, destination.headers ]).to eq([ true, { "Authorization" => "Bearer a:b", "X-Api-Key" => "k3y" } ])
  end

  it "explains headers it can't use" do
    destination = build(:destination, endpoint:, header_pairs: pairs([ "", "orphan" ], %w[Host evil.example], [ "Bad Name", "x" ], %w[host again]))

    expect(errors_on(destination, :headers)).to contain_exactly(include("need a name"), include("can't set Host"), include("isn't a valid header name"),
                                                                include("host is listed twice"))
  end

  it "keeps headers encrypted" do
    destination = create(:destination, endpoint:, headers: { "Authorization" => "Bearer topsecret" })
    stored = described_class.connection.select_value("SELECT headers FROM destinations WHERE id = #{described_class.connection.quote(destination.id)}")

    expect([ stored.include?("topsecret"), destination.reload.headers ]).to eq([ false, { "Authorization" => "Bearer topsecret" } ])
  end

  it "is labelled by its name, else its host" do
    expect([ build(:destination, name: "Orders API").label, build(:destination).label ]).to eq([ "Orders API", "api.example.com" ])
  end
end
