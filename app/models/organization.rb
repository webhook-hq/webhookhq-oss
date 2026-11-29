# Members join through memberships; workspaces (and everything inside them) belong to the
# organization, never to a user.
class Organization < ApplicationRecord
  include Versioned
  versioned unless: ->(organization) { organization.slug == Bin::ORGANIZATION_SLUG }
  # Its history goes with it (the audit database has no foreign keys to cascade).
  after_destroy_commit { AuditVersion.where(organization_id: id).delete_all }

  SLUG_FORMAT = /[a-z0-9](?:[a-z0-9-]{0,38}[a-z0-9])?/
  # Organization slugs share the URL space with the app's own paths (app.webhookhq.test/<slug>).
  RESERVED_SLUGS = %w[
    about account accounts admin api app assets auth b cable confirmation dashboard docs edit help
    in invitation invitations letter_opener login logout new oauth organizations password pricing settings setup sign-in
    sign-out sign-up signin signup staff status support unlock up users vite vite-dev vite-test www
  ].freeze

  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :invitations, dependent: :delete_all
  has_many :access_tokens, dependent: :delete_all
  # Destroyed one by one, so each clears its ingest cache entry (Endpoint.lookup).
  has_many :endpoints, dependent: :destroy
  has_many :tunnels, dependent: :delete_all
  has_many :slug_aliases, class_name: "OrganizationSlugAlias", dependent: nil # kept: see OrganizationSlugAlias

  after_destroy_commit { PurgeEventsJob.perform_later("organization_id", id) }
  has_many :workspaces, -> { order(:created_at) }, dependent: :destroy, inverse_of: :organization

  normalizes :name, with: ->(name) { name.squish }
  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  validates :name, presence: true, length: { maximum: 100 }
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A#{SLUG_FORMAT}\z/, message: "can only use lowercase letters, numbers and dashes (not at the start or end)" },
                   exclusion: { in: RESERVED_SLUGS, message: "is reserved" }
  validate :slug_not_retired
  validate :slug_unchanged_once_locked, on: :update

  after_update :keep_old_slug, if: :saved_change_to_slug?
  before_destroy :retire_slugs
  after_destroy_commit :expire_slug_lookups
  # Its slug may be remembered as unknown (id_for_slug): a new or renamed organization works at once.
  after_commit -> { Rails.cache.delete(self.class.slug_lookup_key(slug)) }, on: %i[create update], if: :saved_change_to_slug?

  def self.available_slug(text)
    base = text.to_s.parameterize.first(32).delete_suffix("-").presence || "org"
    base = "#{base}-org" if RESERVED_SLUGS.include?(base)
    candidates = [ base, *(2..50).map { |n| "#{base}-#{n}" } ]
    taken = where(slug: candidates).pluck(:slug) + OrganizationSlugAlias.where(slug: candidates).pluck(:slug)
    candidates.find { |slug| taken.exclude?(slug) } || "#{base}-#{SecureRandom.hex(3)}"
  end

  # Public: Builds a new organization with a "Default" workspace and its owner's membership.
  # Saving it saves all three.
  #
  # owner - The User who owns it.
  # name  - The organization's name String; its slug is made from it.
  #
  # Examples
  #
  #   Organization.build_for(user, name: "Acme").save!
  #
  # Returns an unsaved Organization.
  def self.build_for(owner, name:)
    new(name:, slug: available_slug(name)).tap do |organization|
      organization.workspaces.build(name: "Default", slug: "default")
      organization.memberships.build(user: owner, role: :owner)
    end
  end

  # Public: Finds the organization behind an endpoint URL's first segment: its current slug or an
  # old one. Cached for ingest (LookupCache); an unknown slug is remembered for
  # LookupCache::MISS_TTL, until an organization takes it.
  #
  # slug - The slug String from the URL.
  #
  # Returns the organization's id String, or nil for an unknown slug.
  def self.id_for_slug(slug)
    LookupCache.fetch(slug_lookup_key(slug)) do
      where(slug:).pick(:id) || OrganizationSlugAlias.where(slug:).where.not(organization_id: nil).pick(:organization_id)
    end
  end

  def self.slug_lookup_key(slug) = "organization-slug/#{slug}"

  # Public: Gives the slug as stored, for URLs: after a rename that fails validation the
  # organization still lives at its old slug, and the page showing the error must still build
  # its links.
  #
  # Returns the slug String.
  def to_param = slug_in_database || slug

  # Public: Checks whether the slug can no longer change. It's the first part of every endpoint
  # URL, so it can't change once there are any: senders are, or soon will be, configured with
  # them.
  #
  # Returns true once the organization has an endpoint, else false.
  def slug_locked? = persisted? && Endpoint.exists?(organization_id: id)

  validates :time_zone, inclusion: { in: ->(_) { TZInfo::Timezone.all_identifiers }, message: "isn't a known time zone" }

  def managers = users.merge(Membership.where(role: %w[owner admin]))
  def owners = users.merge(Membership.where(role: "owner"))

  def slug_not_retired
    return unless slug.present? && will_save_change_to_slug?

    aliases = OrganizationSlugAlias.where(slug:)
    retired = (persisted? ? aliases.where("organization_id IS DISTINCT FROM ?", id) : aliases).exists?
    errors.add(:slug, "was used by another organization and can't be reused") if retired
  end
  private :slug_not_retired

  def slug_unchanged_once_locked
    return unless will_save_change_to_slug? && slug_locked?

    errors.add(:slug, "can't change while the organization has endpoints: it's part of their URLs")
  end
  private :slug_unchanged_once_locked

  # Old endpoint URLs keep working; a slug the organization returns to stops being an alias.
  def keep_old_slug
    slug_aliases.find_or_create_by!(slug: slug_before_last_save)
    slug_aliases.where(slug:).delete_all
  end
  private :keep_old_slug

  def retire_slugs
    slug_aliases.find_or_create_by!(slug:)
    @retired_slugs = slug_aliases.pluck(:slug)
  end
  private :retire_slugs

  def expire_slug_lookups
    @retired_slugs.to_a.each { |old| Rails.cache.delete(self.class.slug_lookup_key(old)) }
  end
  private :expire_slug_lookups

  # Public: Gives the organization its versions are filed under, for its audit trail (Versioned).
  #
  # Returns the organization's own id String.
  def audit_organization_id = id
end
