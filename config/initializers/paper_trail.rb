# Versions of what changed (Versioned) are AuditVersions in the audit database, stored as JSON
# text with secrets masked.
Rails.application.config.to_prepare do
  PaperTrail.serializer = AuditVersion::Serializer
end
