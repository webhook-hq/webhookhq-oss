# The domain part of email addresses, and whether it identifies a company (acme.com) rather than
# a personal email provider (gmail.com), so onboarding can suggest the company's name.
module EmailDomain
  PERSONAL = %w[
    gmail.com googlemail.com outlook.com hotmail.com live.com msn.com yahoo.com ymail.com icloud.com me.com mac.com
    aol.com proton.me protonmail.com pm.me gmx.com gmx.de mail.com zoho.com yandex.com hey.com fastmail.com
    example.com example.org example.net
  ].freeze

  module_function

  def company?(domain) = domain.present? && domain.include?(".") && PERSONAL.exclude?(domain)
end
