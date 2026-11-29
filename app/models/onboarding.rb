# The one-time setup after signing up (not from an invitation): name the organization created at
# sign-up and optionally invite teammates.
class Onboarding
  include ActiveModel::Model
  include ActiveModel::Attributes

  MAX_INVITES = 9 # a handful at setup; more from the Members page

  attribute :organization_name, :string
  attribute :invite_emails, :string
  attribute :time_zone, :string # the browser's, filled in by the page

  attr_reader :user, :organization

  validates :organization_name, presence: true, length: { maximum: 100 }
  validate :invite_emails_are_valid

  def initialize(user:, organization:, **attributes)
    @user = user
    @organization = organization
    super(**attributes)
    self.organization_name ||= suggested_name
  end

  # Public: Suggests an organization name from the user's email domain.
  #
  # Examples
  #
  #   # priya@acme.com
  #   onboarding.suggested_name
  #   # => "Acme"
  #
  # Returns the name String; the organization's current name for gmail.com and friends.
  def suggested_name
    domain = user.email.split("@").last.to_s.downcase
    return organization.name unless EmailDomain.company?(domain)

    labels = domain.split(".")
    # acme.co.uk, acme.com.au: the company is before the two-part suffix.
    company = labels.size > 2 && labels[-1].size == 2 && %w[co com org net ac gov edu].include?(labels[-2]) ? labels[-3] : labels[-2]
    company.present? ? company.tr("-", " ").titleize : organization.name
  end

  def emails
    @emails ||= invite_emails.to_s.split(/[\s,;]+/).map { |e| e.strip.downcase }.compact_blank.uniq - [ user.email ]
  end

  def save
    return false unless valid?

    Organization.transaction do
      rename_organization
      organization.update!(time_zone:) if TimeZones.valid?(time_zone)
      invite_everyone if emails.any?
      user.update!(onboarding_pending: false)
    end
    @invitations.to_a.each(&:deliver)
    true
  rescue ActiveRecord::RecordInvalid => e
    errors.add(:base, e.record.errors.full_messages.to_sentence)
    false
  end

  def skip! = user.update!(onboarding_pending: false)

  private

  def rename_organization
    organization.name = organization_name
    base = organization_name.parameterize.first(32).delete_suffix("-")
    organization.slug = Organization.available_slug(organization_name) unless base.blank? || base == organization.slug
    organization.save!
  end

  def invite_everyone
    @invitations = emails.map do |email|
      organization.invitations.create!(email:, role: "member", invited_by: user)
    end
  end

  def invite_emails_are_valid
    invalid = emails.grep_v(URI::MailTo::EMAIL_REGEXP)
    errors.add(:invite_emails, "has addresses that don't look right: #{invalid.to_sentence}") if invalid.any?
    errors.add(:invite_emails, "can have up to #{MAX_INVITES} addresses here; invite more from the Members page") if emails.size > MAX_INVITES
  end
end
