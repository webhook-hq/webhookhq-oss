# Per-request context for the signed-in user and the organization/workspace in the URL, and the
# request id. Who acted (user or API access token) is also what Auditable records.
class Current < ActiveSupport::CurrentAttributes
  attribute :user, :membership, :organization, :workspace
  attribute :access_token
  attribute :audit_outcome, :audit_ids # set by Auditable while it logs
  # The request id (RequestIds), or the id of work no request started (WhqLog.work, jobs): jobs
  # enqueued now carry it (ApplicationJob).
  attribute :request_id
end
