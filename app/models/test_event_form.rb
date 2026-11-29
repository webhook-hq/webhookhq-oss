# The "Send a signed test event" form: which sample (TestEvents), the secret to sign it with
# (the endpoint's saved one if it's for the same provider), its body, and where it goes.
class TestEventForm
  include ActiveModel::Model

  attr_accessor :provider, :event_type, :secret, :body, :target, :destination_id, :url

  validates :provider, inclusion: { in: TestEvents::PROVIDERS.keys, message: "must be Stripe, GitHub or Shopify" }
  validates :event_type, inclusion: { in: ->(form) { TestEvents::PROVIDERS.dig(form.provider, :types) || [] }, message: "isn't one of the samples" }
  validates :secret, presence: { message: "is needed to sign it" }
  validates :body, length: { maximum: EditedRequest::MAX_BODY }

  def provider_name = TestEvents.name(provider)
end
