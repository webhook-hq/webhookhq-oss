# Every email, Devise's included (its parent_mailer). Mail comes from a no-reply address, so
# replies go to support (config.x.support_email).
class ApplicationMailer < ActionMailer::Base
  default from: -> { Devise.mailer_sender }, reply_to: -> { Rails.configuration.x.support_email }
  layout "mailer"
  helper :email
  self.delivery_job = EmailDeliveryJob
end
