# Token for the CLI, REST API and MCP server. Personal tokens act as their user in one
# organization and are deleted when the user leaves it; service tokens (CI) belong to the
# organization alone. Only a SHA-256 digest is stored, so a token is shown once, at creation.
#
# Format: "whq_" + 36 random base62 characters + a 6-character CRC32 checksum, so leaked tokens
# are easy to spot and secret scanners can check them without asking us.
class AccessToken < ApplicationRecord
  include Versioned
  versioned ignore: %i[last_used_at]

  PREFIX = "whq_".freeze
  BASE62 = [ *"0".."9", *"A".."Z", *"a".."z" ].freeze
  FORMAT = /\A#{PREFIX}[0-9A-Za-z]{42}\z/
  EXPIRY_OPTIONS = { "30 days" => 30, "90 days" => 90, "1 year" => 365, "Never" => nil }.freeze
  # Writing last_used_at on every request would add a write per API call.
  LAST_USED_PRECISION = 1.minute

  belongs_to :organization
  belongs_to :user, optional: true
  belongs_to :created_by, class_name: "User", optional: true

  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: 60 }
  validate :user_is_a_member, on: :create

  before_validation :generate, on: :create

  scope :active, -> { where(expires_at: nil).or(where(expires_at: Time.current..)) }
  scope :personal, -> { where.not(user_id: nil) }
  scope :service, -> { where(user_id: nil) }

  # The raw token, only available right after creation.
  attr_reader :token

  def self.digest(token) = Digest::SHA256.hexdigest(token.to_s)

  # Public: Finds the active token for a raw token string and records when it was used.
  # Malformed tokens and bad checksums are rejected without a database query.
  #
  # token - The raw token String from the request (anything else is rejected).
  #
  # Returns the AccessToken, or nil when the token is malformed, unknown or expired.
  def self.authenticate(token)
    return unless valid_format?(token)

    access_token = active.includes(:organization, :user).find_by(token_digest: digest(token))
    access_token&.touch_last_used
    access_token
  end

  def self.valid_format?(token)
    token.is_a?(String) && token.match?(FORMAT) && checksum(token[PREFIX.length, 36]) == token[-6..]
  end

  def self.checksum(body) = base62(Zlib.crc32(body)).rjust(6, "0")

  def self.base62(number)
    digits = []
    loop do
      number, remainder = number.divmod(62)
      digits.unshift(BASE62[remainder])
      break if number.zero?
    end
    digits.join
  end

  def service? = user_id.nil?
  def expired? = expires_at&.past? || false

  # Public: Sets the expiry from the form's choice ("30 days" etc., EXPIRY_OPTIONS).
  #
  # days - The Integer or String number of days, or nil/blank for no expiry.
  #
  # Returns nothing.
  def expires_in_days=(days)
    self.expires_at = days.presence && days.to_i.days.from_now
  end

  def touch_last_used
    return if last_used_at&.after?(LAST_USED_PRECISION.ago)

    update_column(:last_used_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def generate
    body = Array.new(36) { BASE62[SecureRandom.random_number(62)] }.join
    @token = "#{PREFIX}#{body}#{self.class.checksum(body)}"
    self.token_digest = self.class.digest(@token)
    self.token_hint = @token.first(PREFIX.length + 4)
  end

  def user_is_a_member
    errors.add(:user, "isn't a member of this organization") if user && !organization.memberships.exists?(user:)
  end
end
