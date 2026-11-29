# A running `whq listen`: it receives one endpoint's webhooks over Action Cable (TunnelChannel)
# and sends them to an app on the developer's machine (queued mode: WebhookHQ has already
# answered the sender). The CLI sends a heartbeat every HEARTBEAT; a tunnel not heard from for
# STALE_AFTER is closed (Tunnel.close_stale!).
class Tunnel < ApplicationRecord
  HEARTBEAT = 30.seconds
  STALE_AFTER = 2.minutes

  belongs_to :organization
  belongs_to :endpoint
  belongs_to :access_token
  belongs_to :user, optional: true

  scope :open, -> { where(disconnected_at: nil, last_seen_at: STALE_AFTER.ago..) }

  normalizes :name, with: ->(name) { name.to_s.strip.first(100) }

  validates :name, presence: true
  validates :target, presence: true, length: { maximum: 200 }

  before_validation(on: :create) { self.last_seen_at ||= Time.current }

  def stream = "tunnel:#{id}"
  def label = "#{name} → #{target}"
  def open? = disconnected_at.nil? && last_seen_at > STALE_AFTER.ago

  def seen! = update_column(:last_seen_at, Time.current) # rubocop:disable Rails/SkipsModelValidations

  # Public: Ends the tunnel; webhooks it hadn't answered yet are marked failed. Does nothing if
  # it has already ended.
  #
  # Returns nothing.
  def disconnect!
    return if disconnected_at

    update!(disconnected_at: Time.current)
    Delivery.where(tunnel_id: id, state: "pending", received_at: (created_at - 1.day)..) # only partitions since it opened
            .update_all(state: "failed", completed_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # Public: Checks the tunnel's token may still see its endpoint, the way the API does: the token
  # hasn't expired, and a personal token's member is still in the organization. Access is checked
  # when the tunnel opens, so a member who left, or whose token expired, would otherwise keep
  # receiving its webhooks for as long as the CLI keeps sending heartbeats.
  #
  # Returns true or false.
  def authorized?
    token = AccessToken.active.find_by(id: access_token_id)
    return false unless token
    return true if token.service?

    organization.memberships.exists?(user_id: token.user_id)
  end

  def self.close_stale!
    where(disconnected_at: nil, last_seen_at: ...STALE_AFTER.ago).find_each(&:disconnect!)
  end
end
