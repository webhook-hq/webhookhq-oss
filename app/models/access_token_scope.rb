# What an access token can see and change, shared by the REST API and the MCP server: every
# workspace of its organization, for personal tokens (whose member opens every workspace) and
# service tokens alike.
#
#   scope = AccessTokenScope.new(token)
#   scope.endpoints.find_by!(slug: "stripe")
#   scope.find_event("8c1e2f0")  # a full id, or the short id the CLI and dashboard show
class AccessTokenScope
  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
  SHORT_ID = /\A\h{7,32}\z/ # the short ids `whq listen` and the dashboard show
  SHORT_ID_WINDOW = 30.days

  # Raised when a short id matches more than one event.
  class AmbiguousId < StandardError; end

  attr_reader :token

  def initialize(token)
    @token = token
  end

  def organization = token.organization
  def user = token.user

  def workspaces = organization.workspaces
  def endpoints = Endpoint.where(workspace: workspaces)

  # Public: Finds an event on an endpoint the token can see, by its full id or a short id
  # (the first 7 to 32 hex characters, events of the last 30 days).
  #
  # id - The id String.
  #
  # Returns the Event.
  # Raises ActiveRecord::RecordNotFound when there's no such event the token can see, and
  #   AmbiguousId when a short id matches more than one.
  def find_event(id)
    id = id.to_s.downcase
    scope = Event.where(endpoint_id: endpoints.select(:id))
    return scope.find(id) if id.match?(UUID)
    raise ActiveRecord::RecordNotFound unless id.match?(SHORT_ID)

    matches = scope.where(received_at: SHORT_ID_WINDOW.ago..).where("replace(events.id::text, '-', '') LIKE ?", "#{id}%").limit(2).to_a
    raise ActiveRecord::RecordNotFound if matches.empty?
    raise AmbiguousId if matches.size > 1

    matches.first
  end
end
