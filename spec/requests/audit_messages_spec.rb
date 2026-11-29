require "rails_helper"

# Every route of the app and the API is audited (Auditable), so each needs a
# message in config/audit.yml.
RSpec.describe "Audit messages" do
  # Not audited: ingest (one lookup and one insert per webhook) and framework routes.
  let(:unaudited) { %r{\A(ingest/|active_storage/|letter_opener_web/|rails/|turbo/|action_mailbox/)} }
  let(:routes) do
    Rails.application.routes.routes.filter_map { |route| route.defaults.values_at(:controller, :action) if route.defaults[:controller] }
         .uniq.reject { |controller, _| controller.match?(unaudited) }
  end

  it "has a message for every audited route" do
    missing = routes.reject { |controller, action| ActionAudit::AuditMessages.lookup(controller, action) }

    expect(missing.map { |route| route.join("#") }).to be_empty
  end

  # Audit lines carry no personal data (CLAUDE.md, Audit): these keys held email addresses, names,
  # labels someone typed or customers' URLs. People and things go after the message as ids.
  it "interpolates no email, member, token, target or other personal value" do
    flatten = ->(hash) { hash.flat_map { |_, value| value.is_a?(Hash) ? flatten.(value) : [ value ] } }
    keys = flatten.(ActionAudit::AuditMessages.messages).flat_map { |message| message.to_s.scan(/%\{(\w+)\}/).flatten }

    expect(keys.uniq & %w[email member token target destination name label url user]).to be_empty
  end

  it "has no message for routes that don't exist" do
    flatten = ->(hash, prefix = nil) { hash.flat_map { |key, value| value.is_a?(Hash) ? flatten.(value, [ prefix, key ].compact.join("/")) : [ [ prefix, key ] ] } }
    known = routes.map { |controller, action| [ controller, action ] }

    expect(flatten.(ActionAudit::AuditMessages.messages) - known).to be_empty
  end
end
