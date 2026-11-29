require "rails_helper"

RSpec.describe EmailQuota do
  let(:user) { build_stubbed(:user) }
  let(:organization) { build_stubbed(:organization) }

  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  def take(count, as: user) = described_class.take(:invitations, count, user: as, organization:)

  def sent(scope, id) = Rails.cache.read("email-quota/invitations/#{scope}/#{id}", raw: true).to_i

  it "counts emails per user and per organization up to the limit, and counts nothing it refuses" do
    results = [ take(20), take(10), take(1) ]

    expect([ results, sent(:user, user.id), sent(:organization, organization.id) ]).to eq([ [ true, true, false ], 30, 30 ])
  end

  it "keeps the organization's limit across its members, giving back the member's count when refused" do
    Rails.cache.write("email-quota/invitations/organization/#{organization.id}", 60, raw: true)

    expect([ take(1), sent(:user, user.id) ]).to eq([ false, 0 ])
  end

  it "says so in a warning, with ids only" do
    Rails.cache.write("email-quota/invitations/user/#{user.id}", 30, raw: true)
    lines = capture_log(levels: true) { take(2) }

    expect(lines.sole).to match(/\AWARN .*Emails rate limited kind=invitations emails=2 user_id=#{user.id} organization_id=#{organization.id} outcome=skipped\z/)
  end

  it "lets emails through when Valkey can't count, like Rails' rate_limit" do
    allow(Rails.cache).to receive(:increment).and_return(nil)

    expect(take(500)).to be(true)
  end
end
