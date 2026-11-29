# A paper_trail version of a Versioned record, in the audit database: who created, changed or
# deleted what in an organization. Deleted after
# RETENTION (EventRetention) or with the organization. Secrets are masked before they're stored
# (Serializer), so versions never hold them.
class AuditVersion < AuditRecord
  include PaperTrail::VersionConcern

  self.table_name = "versions"

  RETENTION = 1.year

  # Masked values: secrets, encrypted columns and digests. A destination URL keeps its host, so
  # the log can say where forwarding went without the credentials URLs can carry.
  MASKED = %w[signing_secret headers auth_secret_digest token_digest view_token_digest otp_secret].freeze
  HOST_ONLY = %w[url].freeze

  # JSON in text columns, masking as it writes.
  module Serializer
    module_function

    def load(string) = ActiveSupport::JSON.decode(string)

    def dump(hash) = ActiveSupport::JSON.encode(hash.to_h { |key, value| [ key, mask(key.to_s, value) ] })

    def mask(key, value)
      return value if value.nil? || value == [ nil, nil ]
      return value.is_a?(Array) ? value.map { |v| v && "[FILTERED]" } : "[FILTERED]" if MASKED.include?(key)
      return value.is_a?(Array) ? value.map { |v| host_only(v) } : host_only(value) if HOST_ONLY.include?(key)

      value
    end

    # Reduces a URL to its scheme and host. paper_trail hands over encrypted columns as stored,
    # so the URL is decrypted first.
    #
    # url - The URL String, encrypted or not, or nil.
    #
    # Examples
    #
    #   host_only("https://user:pass@example.com/hooks?key=1")
    #   # => "https://example.com/…"
    #
    # Returns the masked URL String ("[FILTERED]" when it has no host), or nil for nil.
    def host_only(url)
      return if url.nil?

      uri = URI.parse(decrypted(url.to_s))
      uri.host ? "#{uri.scheme}://#{uri.host}/…" : "[FILTERED]"
    rescue URI::InvalidURIError
      "[FILTERED]"
    end

    def decrypted(value)
      ActiveRecord::Encryption.encryptor.encrypted?(value) ? ActiveRecord::Encryption.encryptor.decrypt(value) : value
    rescue ActiveRecord::Encryption::Errors::Base
      ""
    end
  end

  # Public: Names who's acting now, for whodunnit (Auditable#user_for_paper_trail).
  #
  # Examples
  #
  #   AuditVersion.actor_key
  #   # => "user:5f0c..."
  #
  # Returns a "token:" or "user:" id String, or nil for WebhookHQ's own jobs.
  def self.actor_key
    if Current.access_token then "token:#{Current.access_token.id}"
    elsif Current.user then "user:#{Current.user.id}"
    end
  end
end
