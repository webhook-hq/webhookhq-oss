# Base for models in the audit database (config/database.yml), kept apart from the primary.
class AuditRecord < ActiveRecord::Base
  self.abstract_class = true

  connects_to database: { writing: :audit, reading: :audit }
end
