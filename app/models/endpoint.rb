# A capture URL inside a workspace: in.webhookhq.test/<organization slug>/<endpoint slug>. The
# endpoint slug is random unless one is chosen, and unique within the organization. Senders keep using the URL, so renaming the organization keeps old URLs working
# (OrganizationSlugAlias); changing the endpoint slug does break them, and the form says so.
class Endpoint < ApplicationRecord
  include Versioned
  versioned if: ->(endpoint) { endpoint.workspace_id.present? } # not instant bins

  SLUG_FORMAT = /[a-z0-9](?:[a-z0-9-]{2,46}[a-z0-9])/
  RANDOM_SLUG_LENGTH = 10
  # Slugs that would look official.
  RESERVED_SLUGS = %w[admin api webhookhq].freeze

  belongs_to :organization
  belongs_to :workspace, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  # Removed by PurgeEventsJob, not by Rails.
  has_many :events, -> { recent }, inverse_of: :endpoint
  has_many :destinations, -> { order(:created_at) }, dependent: :destroy, inverse_of: :endpoint

  include HeaderPairs
  header_pairs_for :response_headers, reserved: EndpointResponse::RESERVED_HEADERS, reason: "WebhookHQ sets it"

  # Signature debugger (Signatures): the provider's scheme and its secret, encrypted.
  encrypts :signing_secret
  validates :signature_scheme, inclusion: { in: Signatures::SCHEMES.keys }, allow_nil: true
  validates :signing_secret, presence: { message: "is needed to check signatures" }, length: { maximum: 500 }, if: :signature_scheme

  def checks_signatures? = signature_scheme.present? && signing_secret.present?

  # Public: Shows the signing secret's start and end, so people can tell which one is saved.
  #
  # Examples
  #
  #   endpoint.masked_signing_secret
  #   # => "whsec_…3f9a"
  #
  # Returns a String, or nil without a secret.
  def masked_signing_secret = signing_secret && "#{signing_secret.first(6)}…#{signing_secret.last(4)}"

  normalizes :name, with: ->(name) { name.squish }
  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  validates :name, presence: true, length: { maximum: 80 }
  validates :slug, presence: true, uniqueness: { scope: :organization_id }, format: { with: /\A#{SLUG_FORMAT}\z/, message: "must be 4–48 lowercase letters, numbers or dashes" },
                   exclusion: { in: RESERVED_SLUGS, message: "is reserved" }
  validates :response_status, numericality: { only_integer: true, in: 200..599, message: "must be between 200 and 599" }, allow_nil: true
  validates :response_delay_ms, numericality: { only_integer: true, in: 0..EndpointResponse::MAX_DELAY_MS, message: "must be 0 to 5,000 ms" }
  validates :response_body, length: { maximum: EndpointResponse::MAX_BODY }
  validate :url_unchanged_once_used, on: :update

  # Optional sender authentication: senders must include a header with a secret,
  # like "Authorization: Bearer whsk_..." or "X-Api-Key: ...". Without one, the endpoint is open.
  SECRET_PREFIX = "whsk_".freeze
  HEADER_NAME_FORMAT = /\A[A-Za-z0-9][A-Za-z0-9-]{0,63}\z/

  normalizes :auth_header_name, with: ->(name) { name.strip.presence }

  validates :auth_header_name, format: { with: HEADER_NAME_FORMAT, message: "must be a header name like X-Api-Key" }, allow_nil: true
  validates :auth_secret_digest, presence: { message: "is missing: enter one or generate one" }, if: :auth_header_name?

  # The secret senders must send. Only its digest is kept; the raw value is available right after
  # it's set, to show once.
  attr_reader :auth_secret

  def auth_secret=(value)
    return if value.blank?

    @auth_secret = value.to_s.strip
    self.auth_secret_digest = EndpointAuth.digest(@auth_secret)
  end

  def generate_auth_secret = self.auth_secret = "#{SECRET_PREFIX}#{SecureRandom.base58(32)}"

  def protected? = auth_header_name.present?

  # Public: Makes the endpoint open again (not saved).
  #
  # Returns nothing.
  def remove_auth = assign_attributes(auth_header_name: nil, auth_secret_digest: nil)

  # Public: Shows the header line senders send.
  #
  # secret - The String to show as the secret (default: "<secret>").
  #
  # Examples
  #
  #   endpoint.auth_header_example
  #   # => "Authorization: Bearer <secret>"
  #
  # Returns the header line String.
  def auth_header_example(secret = "<secret>")
    auth_header_name.to_s.casecmp?("Authorization") ? "Authorization: Bearer #{secret}" : "#{auth_header_name}: #{secret}"
  end

  before_validation :generate_slug, on: :create
  after_commit :expire_lookup
  after_destroy_commit { PurgeEventsJob.perform_later("endpoint_id", id) }

  def to_param = slug

  # Public: Checks whether a webhook has arrived. Once one has, someone is sending to this URL:
  # changing the slug would silently break them, so it's locked.
  #
  # Returns true or false.
  def received_events? = Event.where(endpoint_id: id).exists?

  def url_locked? = persisted? && received_events?

  # Public: Checks whether ingest replies with something other than the default 200 with an
  # empty body.
  #
  # Returns true or false.
  def custom_response? = response_status.present? || response_headers.present? || response_body.present? || response_delay_ms.positive?

  def reset_response = assign_attributes(response_status: nil, response_headers: {}, response_body: nil, response_delay_ms: 0)

  # Public: Checks whether this is an instant bin (Bin): no workspace, and it expires.
  #
  # Returns true or false.
  def bin? = workspace_id.nil? && expires_at.present?
  def expired? = expires_at&.past? || false

  def url = "#{Rails.configuration.x.ingest_url}/#{organization.slug}/#{slug}"

  # Public: Looks up what ingest needs about the endpoint at <organization slug>/<endpoint
  # slug>, cached so a webhook costs no queries (LookupCache). Unknown URLs are remembered for
  # LookupCache::MISS_TTL; creating or renaming an endpoint deletes its entry, so a new endpoint
  # works at once, and entries are expired whenever an endpoint changes or goes away.
  #
  # organization_slug - The organization slug String from the URL (aliases work too).
  # slug              - The endpoint slug String from the URL.
  #
  # Returns a Hash with :id, :organization_id, :workspace_id, :auth_header_name,
  #   :auth_secret_digest, :bin, :expires_at (Integer epoch) and :response, or nil when there's
  #   no such endpoint.
  def self.lookup(organization_slug, slug)
    organization_id = Organization.id_for_slug(organization_slug) or return

    LookupCache.fetch(lookup_key(organization_id, slug)) do
      find_by(organization_id:, slug:)&.then do |e|
        { id: e.id, organization_id: e.organization_id, workspace_id: e.workspace_id,
          auth_header_name: e.auth_header_name, auth_secret_digest: e.auth_secret_digest, bin: e.bin?, expires_at: e.expires_at&.to_i,
          response: e.lookup_response }
      end
    end
  end

  def self.lookup_key(organization_id, slug) = "endpoint-lookup/#{organization_id}/#{slug}"

  # Public: Builds the custom response for ingest's cached lookup.
  #
  # Returns a Hash with :status, :headers, :body and :delay_ms, or nil for the default reply.
  def lookup_response
    return unless custom_response?

    { status: response_status, headers: response_headers, body: response_body, delay_ms: response_delay_ms }
  end

  def expire_lookup! = expire_lookup

  private

  def generate_slug
    return if slug.present?

    self.slug = loop do
      candidate = Array.new(RANDOM_SLUG_LENGTH) { [ *"a".."z", *"0".."9" ].sample(random: SecureRandom) }.join
      break candidate unless Endpoint.exists?(organization_id:, slug: candidate)
    end
  end

  def url_unchanged_once_used
    return unless will_save_change_to_slug? && received_events?

    errors.add(:slug, "can't change once webhooks have arrived: senders already use this URL. Create a new endpoint for a different URL.")
  end

  def expire_lookup
    Rails.cache.delete(self.class.lookup_key(organization_id, slug))
    Rails.cache.delete(self.class.lookup_key(organization_id, slug_previously_was)) if slug_previously_changed?
  end
end
