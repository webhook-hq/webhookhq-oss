# Records of an organization that keep a history with paper_trail (AuditVersion, in the audit
# database), for its audit trail: who created, changed or deleted them. Columns that change on
# their own (counters, last used) are ignored, so they don't fill the log.
#   versioned ignore: %i[last_used_at]
module Versioned
  extend ActiveSupport::Concern

  class_methods do
    def versioned(ignore: [], **options)
      has_paper_trail versions: { class_name: "AuditVersion" }, ignore: [ :updated_at, *ignore ],
                      meta: { organization_id: :audit_organization_id, workspace_id: :audit_workspace_id }, **options
    end
  end

  def audit_organization_id = self[:organization_id]
  def audit_workspace_id = (self[:workspace_id] if has_attribute?(:workspace_id))
end
