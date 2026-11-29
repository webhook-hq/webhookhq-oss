require "rails_helper"
require Rails.root.join("spec/mailers/previews/emails_preview")

# Every email (EmailsPreview lists them all) uses the branded layout, with its styles inlined
# for mail apps that drop <style>, and has a plain-text version.
RSpec.describe "Emails" do
  EmailsPreview.emails.each do |email|
    it "renders #{email} with the branded layout, a preheader, the instance name in the footer and a text part" do
      message = EmailsPreview.call(email)
      html, text = message.html_part.body.to_s, message.text_part.body.to_s

      expect([ html, text ]).to match([ include("email-logo", "logo-bracket.png", 'style="', 'class="email-preheader"', 'class="email-eyebrow"', Rails.configuration.x.instance_name,
                                                "mailto:#{Rails.configuration.x.support_email}"),
                                        include("#{Rails.configuration.x.instance_name}: ", "Support: #{Rails.configuration.x.support_email}") ])
    end

    # Gmail clips messages over 102 KB, hiding the footer and anything after the cut.
    it "keeps #{email} well under Gmail's clipping size" do
      expect(EmailsPreview.call(email).html_part.body.to_s.bytesize).to be < 51 * 1024
    end
  end

  # A button's URL also shows as text under it, for mail apps that block or mangle buttons.
  without_button = %w[account_deleted email_changed organization_deleted password_changed]
  (EmailsPreview.emails - without_button).each do |email|
    it "follows every button in #{email} with its link in plain text" do
      html = EmailsPreview.call(email).html_part.body.to_s
      buttons = html.scan(/class="email-button" href="([^"]+)"/).flatten

      expect(buttons).to be_present.and(all(satisfy { |url| html.include?(%(class="email-fallback-link" href="#{url}")) }))
    end
  end

  it "uses the first paragraph as the preheader when an email doesn't set one" do
    html = EmailsPreview.call(:password_changed).html_part.body.to_s

    expect(html[%r{<div class="email-preheader"[^>]*>([^<]*)}, 1]).to start_with("The password of your WebhookHQ account, priya@acme.dev, has just been changed.")
  end

  # Mail comes from a no-reply address, so replies go to support.
  EmailsPreview.emails.each do |email|
    it "sets Reply-To to support on #{email}" do
      expect(EmailsPreview.call(email).reply_to).to eq([ "support@webhookhq.test" ])
    end
  end

  it "links the invitation preview through the mailer's URL options, port included" do
    allow(ActionMailer::Base).to receive(:default_url_options).and_return(host: "app.webhookhq.test", protocol: "http", port: 3000)

    expect(EmailsPreview.call(:invitation).text_part.body.to_s).to include("http://app.webhookhq.test:3000/invitation?token=sample-token")
  end

  # Active Job would log every job's arguments at info, unfiltered (config.active_job.log_arguments).
  it "keeps the address and raw token out of the log when an email is queued" do
    invitation = create(:invitation, email: "priya@example.com")
    lines = capture_log { InvitationMailer.with(invitation:, token: "raw-invitation-token").invitation.deliver_later }

    expect(lines.join("\n")).to include("Enqueued EmailDeliveryJob").and(exclude("priya@example.com", "raw-invitation-token"))
  end
end
