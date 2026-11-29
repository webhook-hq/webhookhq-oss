# Groups endpoints inside an organization, e.g. "Production" and "Staging". URLs look like
# app.webhookhq.test/<organization slug>/<workspace slug>.
class Workspace < ApplicationRecord
  include Versioned
  versioned

  # Workspace slugs share the URL space with organization pages (app.webhookhq.test/acme/settings).
  RESERVED_SLUGS = %w[settings members new edit invitations workspaces].freeze

  belongs_to :organization
  has_many :endpoints, -> { order(:created_at) }, dependent: :destroy, inverse_of: :workspace

  after_destroy_commit { PurgeEventsJob.perform_later("workspace_id", id) }

  normalizes :name, with: ->(name) { name.squish }
  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  validates :name, presence: true, length: { maximum: 60 }
  validates :slug, presence: true, uniqueness: { scope: :organization_id },
                   format: { with: /\A#{Organization::SLUG_FORMAT}\z/ },
                   exclusion: { in: RESERVED_SLUGS, message: "is reserved" }

  before_validation :generate_slug, on: :create

  def to_param = slug

  private

  def generate_slug
    return if slug.present? || name.blank?

    base = name.parameterize.first(32).delete_suffix("-").presence || "workspace"
    base = "#{base}-workspace" if RESERVED_SLUGS.include?(base)
    taken = organization ? organization.workspaces.where("slug LIKE ?", "#{base}%").pluck(:slug) : []
    self.slug = ([ base ] + (2..50).map { |n| "#{base}-#{n}" }).find { |candidate| taken.exclude?(candidate) }
  end

  # For its audit trail (Versioned).
  def audit_workspace_id = id
end
