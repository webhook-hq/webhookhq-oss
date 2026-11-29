# Caps the emails people can make WebhookHQ send to addresses they type (invitations), so an
# account can't use them to send mail in bulk from our domain. Counts emails, not requests (one
# form can invite several people), per user and per organization over WINDOW,
# in Rails.cache (Valkey). Like Rails' rate_limit, it lets everything through when Valkey can't
# count: a short outage shouldn't stop people inviting.
module EmailQuota
  WINDOW = 1.hour
  # Generous for real use: a busy team invites in batches.
  LIMITS = {
    invitations: { user: 30, organization: 60 }
  }.freeze

  module_function

  # Public: Counts emails about to be sent, unless they'd take the user or the organization past
  # its limit for the hour (then nothing is counted, and a warning is logged).
  #
  # kind         - The Symbol kind of email, a key of LIMITS (:invitations).
  # count        - The Integer number of emails.
  # user         - The User sending them.
  # organization - The Organization they're sent from.
  #
  # Examples
  #
  #   EmailQuota.take(:invitations, emails.size, user: current_user, organization: current_organization)
  #   # => true
  #
  # Returns true when the emails may be sent, false when a limit is reached.
  def take(kind, count, user:, organization:)
    counted = []
    allowed = { user: user.id, organization: organization.id }.all? do |scope, id|
      key = "email-quota/#{kind}/#{scope}/#{id}"
      sent = Rails.cache.increment(key, count, expires_in: WINDOW) or next true
      counted << key
      sent <= LIMITS.fetch(kind).fetch(scope)
    end
    return true if allowed

    counted.each { Rails.cache.decrement(it, count) }
    Rails.logger.warn(WhqLog.line("Emails rate limited", kind:, emails: count, user_id: user.id, organization_id: organization.id, outcome: "skipped"))
    false
  end
end
