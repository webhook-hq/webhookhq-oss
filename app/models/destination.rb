# A server an endpoint forwards its webhooks to. Every event the endpoint captures gets a
# Delivery to each of its destinations (fan-out), with the destination's own headers added (an
# API key, say). The URL and headers are encrypted because they often carry credentials
# (https://user:pass@host, ?token=..., Authorization). After failing continuously for an hour,
# a destination is paused: its deliveries wait, untried, until someone resumes it.
class Destination < ApplicationRecord
  include Versioned
  versioned ignore: %i[consecutive_failures failing_since]

  PAUSE_AFTER = 1.hour
  PAUSE_AFTER_FAILURES = 10
  include HeaderPairs

  # Headers about the connection, or ours: the sender sets them.
  RESERVED_HEADERS = %w[host content-length transfer-encoding connection keep-alive te upgrade trailer].freeze

  belongs_to :organization
  belongs_to :endpoint
  belongs_to :created_by, class_name: "User", optional: true

  encrypts :url
  serialize :headers, coder: JSON, type: Hash
  encrypts :headers

  normalizes :url, with: ->(url) { url.strip }
  normalizes :name, with: ->(name) { name.squish.presence }

  validates :name, length: { maximum: 80 }
  validates :url, presence: true, length: { maximum: 2_000 }
  validate :url_usable
  header_pairs_for :headers, reserved: RESERVED_HEADERS, reserved_prefixes: %w[x-webhookhq-], reason: "it's set for every request"

  before_destroy :cancel_pending_deliveries

  def label = name || uri&.host || url

  def uri
    URI.parse(url)
  rescue URI::InvalidURIError
    nil
  end

  def paused? = paused_at.present?

  # Public: Pauses the destination after it kept failing (Forwarding::Recorder): its deliveries
  # wait, untried, and the organization's owners and admins get an email saying so (DestinationMailer).
  # Does nothing when it's already paused, so a pause is told once.
  #
  # last_failure - The String status or error of the last failed attempt, for the email
  #                (default: nil).
  #
  # Returns nothing.
  # Raises ActiveRecord::RecordInvalid if the destination can't be saved.
  def pause!(last_failure: nil)
    return if paused?

    waiting = transaction do
      update!(paused_at: Time.current)
      DeliveryQueue.where(destination_id: id).update_all(next_attempt_at: nil) # rubocop:disable Rails/SkipsModelValidations
    end
    notify_managers(:paused, waiting:, last_failure:)
  end

  # Public: Resumes a paused destination, clearing its failure streak, and sends everything that
  # waited while it was paused straight away. When it was paused, the organization's owners and
  # admins get an email saying so.
  #
  # Returns nothing.
  # Raises ActiveRecord::RecordInvalid if the destination can't be saved.
  def resume!
    was_paused = paused?
    released = transaction do
      update!(paused_at: nil, consecutive_failures: 0, failing_since: nil)
      DeliveryQueue.where(destination_id: id, next_attempt_at: nil).update_all(next_attempt_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
    notify_managers(:resumed, released:) if was_paused
  end

  private

  # Queued, never sent here: pause! runs on the dispatcher's thread, inside the recorder's
  # transaction, and the jobs share its database, so they only run once the pause commits.
  def notify_managers(email, **details)
    organization.managers.find_each do |user|
      DestinationMailer.with(destination: self, user:, **details).public_send(email).deliver_later
    end
  end

  def url_usable
    return if url.blank?

    parsed = uri
    return errors.add(:url, "must be a full URL starting with https:// or http://") unless parsed.is_a?(URI::HTTP) && parsed.host.present?

    problem = Forwarding::Address.problem_with(parsed.host)
    errors.add(:url, "#{problem}: forwarding only reaches public servers. To test against your own machine, use the CLI.") if problem
  end

  # Its queue rows go with it (foreign key); the deliveries they belonged to stop being pending.
  def cancel_pending_deliveries
    pending = DeliveryQueue.where(destination_id: id).pluck(:delivery_id, :received_at)
    pending.each_slice(500) do |slice|
      Delivery.where(id: slice.map(&:first), received_at: slice.map(&:last).uniq)
              .update_all(state: "cancelled", next_attempt_at: nil, completed_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
