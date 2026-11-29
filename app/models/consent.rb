# What a person agreed to when signing up, as proof: the operator's terms (kind terms), asked
# for only when WHQ_TERMS_URL is set (Consent.terms_required?). Each keeps
# the exact text the checkbox showed (ConsentWording, which the page renders too), the URLs of the
# documents it covers, and where it came from (IP address, user agent, request id).
#
# Append-only: they can't be changed or deleted from the app, and the user is an id without a
# foreign key, so a deleted account leaves its consents.
class Consent < ApplicationRecord
  KINDS = %w[terms].freeze
  USER_AGENT_LIMIT = 255

  belongs_to :user, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :text, :accepted_at, presence: true

  before_update { raise ActiveRecord::ReadOnlyRecord, "consents can't be changed" }
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "consents can't be deleted" }
  after_create_commit :log_recorded

  # Public: Tells whether signing up asks for the terms: only when the operator set
  # WHQ_TERMS_URL.
  #
  # Returns true or false.
  def self.terms_required? = documents.key?("terms")

  # Public: Gives the operator's documents sign-up consent covers: the terms (WHQ_TERMS_URL)
  # and, with them, the privacy policy (WHQ_PRIVACY_URL), when set.
  #
  # Examples
  #
  #   Consent.documents
  #   # => { "terms" => "https://example.com/terms", "privacy" => "https://example.com/privacy" }
  #
  # Returns a Hash of document name String => URL String; empty without WHQ_TERMS_URL.
  def self.documents
    terms = WhqEnv.fetch("TERMS_URL").presence or return {}

    { "terms" => terms, "privacy" => WhqEnv.fetch("PRIVACY_URL").presence }.compact
  end

  # Public: Gives where a consent was given, from the request: the time, IP address, user agent
  # (truncated) and request id.
  #
  # request - The ActionDispatch::Request.
  #
  # Returns a Hash of attributes.
  def self.from_request(request)
    { accepted_at: Time.current, ip_address: request.remote_ip, user_agent: request.user_agent.to_s.first(USER_AGENT_LIMIT).presence,
      request_id: request.request_id }
  end

  # Public: Gives the attributes of the terms consent given when signing up, by email or with
  # GitHub, Google or Microsoft.
  #
  # request - The ActionDispatch::Request.
  #
  # Returns a Hash of attributes, for user.consents.build.
  def self.sign_up_terms(request)
    { kind: "terms", text: ConsentWording.sign_up_terms, documents:, **from_request(request) }
  end

  private

  def log_recorded
    Rails.logger.info(WhqLog.line("Consent recorded", kind:, consent_id: id, user_id:, outcome: "ok"))
  end
end
