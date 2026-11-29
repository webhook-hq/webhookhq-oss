# Audit lines (Auditable, action-audit gem): one line per action, tagged AUDIT, with who did it and
# where, in Rails' text format like every other line (CLAUDE.md, Logging): the message, then
# key=value ids. They go wherever the rest of the log goes (standard output in production); the process and
# request id come from the log tags. Messages never contain request bodies or personal data
# (see Auditable).
#
#   [web] [<request id>] [AUDIT] Invited a member as admin action=organizations/invitations#create
#   outcome=succeeded actor=user:<id> organization_id=<id> invitation_id=<id>
ActionAudit.log_tag = "AUDIT"
ActionAudit.log_formatter = lambda do |controller_path, action_name, message, _params|
  actor = if Current.access_token then "token:#{Current.access_token.id}"
  elsif Current.user then "user:#{Current.user.id}"
  end
  WhqLog.line(message, action: "#{controller_path}##{action_name}", outcome: Current.audit_outcome, actor:,
                       organization_id: Current.organization&.id, workspace_id: Current.workspace&.id, **Current.audit_ids.to_h)
end

# Failed sign-ins never reach a controller action (Devise's failure app answers them), so they
# get their own audit line. Not for pages visited while signed out.
Warden::Manager.before_failure do |_env, options|
  next if options[:scope] != :user || options[:message].in?([ nil, :unauthenticated ])

  Rails.logger.tagged(ActionAudit.log_tag) do
    Rails.logger.info(WhqLog.line("Sign-in refused", reason: options[:message], action: "users/sessions#create", outcome: "failed"))
  end
end
