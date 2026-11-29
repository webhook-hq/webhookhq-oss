require "net/smtp"

# Sends every email (ApplicationMailer.delivery_job, Devise's too), like Action Mailer's own job,
# but tries again when the SMTP server can't take it right now: one that's down, busy or slow
# (a 4xx reply), for about four hours in all. Emails the server refuses (a 5xx reply) aren't
# retried: sending again wouldn't help.
class EmailDeliveryJob < ActionMailer::MailDeliveryJob
  retry_on Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, Errno::ECONNRESET, Net::SMTPServerBusy,
           wait: :polynomially_longer, attempts: 10
end
