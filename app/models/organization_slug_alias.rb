# An organization's earlier URL slug. Endpoint URLs (in.webhookhq.test/<organization>/...) keep
# working under it after a rename, and no other organization can take it. When the organization
# is deleted the alias stays, without an organization, so its old URLs never reach anyone else.
class OrganizationSlugAlias < ApplicationRecord
  belongs_to :organization, optional: true
end
