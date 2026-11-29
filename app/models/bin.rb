# Instant bins: temporary capture URLs without an account, at in.webhookhq.test/b/<slug>. A bin
# is an Endpoint without a workspace, owned by a system organization whose slug is "b"
# (reserved, so no customer can have it). Nobody is a member of that organization, so bins
# never appear in anyone's dashboard or API. Each has a token (only its SHA-256 digest is stored),
# shown once when it's made and kept in the browser's session, never in a URL (BinsController).
# Bins take DAILY_LIMIT events a day and are deleted, with their events, after LIFETIME.
module Bin
  ORGANIZATION_SLUG = "b".freeze
  LIFETIME = 7.days
  DAILY_LIMIT = 100
  NO_DIGEST = ("0" * 64).freeze # compared with when there's no such bin (find)

  module_function

  def organization
    Organization.find_by(slug: ORGANIZATION_SLUG) || create_organization
  end

  # Public: Creates the system organization that owns every bin. The slug is reserved, which is
  # exactly why validations are skipped for this one record.
  #
  # Returns the Organization (the existing one if another process created it first).
  def create_organization
    Organization.new(name: "Instant bins", slug: ORGANIZATION_SLUG).tap { |o| o.save!(validate: false) }
  rescue ActiveRecord::RecordNotUnique
    Organization.find_by!(slug: ORGANIZATION_SLUG)
  end

  # Public: Creates a bin that expires after LIFETIME.
  #
  # Returns an Array of the new Endpoint and its raw token String (shown only now).
  # Raises ActiveRecord::RecordInvalid if the endpoint can't be saved.
  def create!
    token = SecureRandom.urlsafe_base64(24)
    bin = organization.endpoints.create!(name: "Instant bin", expires_at: LIFETIME.from_now, view_token_digest: digest(token))
    [ bin, token ]
  end

  # Public: Finds a bin by its slug, if the token opens it. The token is compared in constant
  # time, against a placeholder when there's no such bin, so both take the same work.
  #
  # slug  - The bin's endpoint slug String.
  # token - The raw token String (from the session or the token form), or nil.
  #
  # Returns the Endpoint, or nil when there's no such bin or the token doesn't match.
  def find(slug, token)
    return if token.blank? || slug.blank?

    bin = organization.endpoints.find_by(slug: slug.to_s)
    expected = bin&.view_token_digest || NO_DIGEST
    bin if ActiveSupport::SecurityUtils.secure_compare(expected, digest(token)) && expected != NO_DIGEST
  end

  def digest(token) = Digest::SHA256.hexdigest(token.to_s)

  # Public: Counts one more webhook for the bin today (UTC). Counted in Valkey, so ingest stays
  # at one insert.
  #
  # bin_id - The bin's endpoint id String.
  #
  # Returns true while the bin is within DAILY_LIMIT (or the cache is unavailable), else false.
  def accept_event?(bin_id)
    count = Rails.cache.increment(counter_key(bin_id), 1, expires_in: 2.days)
    count.nil? || count <= DAILY_LIMIT
  end

  def events_today(bin_id) = Rails.cache.read(counter_key(bin_id), raw: true).to_i.clamp(0, DAILY_LIMIT)

  def counter_key(bin_id) = "bin-events/#{bin_id}/#{Time.current.utc.to_date.iso8601}"

  # Public: Deletes bins past their LIFETIME, with their events (Endpoint destroys purge them).
  #
  # now - The Time to compare expiry with (default: Time.current).
  #
  # Returns nothing.
  def delete_expired(now: Time.current)
    organization.endpoints.where(expires_at: ..now).find_each(&:destroy!)
  end
end
