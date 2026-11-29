require "rails_helper"

RSpec.describe EmailDeliveryJob do
  let(:invitation) { create(:invitation) }

  def deliver_failing_with(error)
    allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(error) # rubocop:disable RSpec/AnyInstance
    InvitationMailer.with(invitation:, token: "raw-token").invitation.deliver_later
    perform_enqueued_jobs(only: described_class)
  end

  it "sends every email, Devise's included" do
    expect([ ApplicationMailer.delivery_job, Devise::Mailer.delivery_job ]).to eq([ described_class, described_class ])
  end

  it "tries again later when the SMTP server is busy" do
    expect { deliver_failing_with(Net::SMTPServerBusy.new("421 Try again later")) }
      .to have_enqueued_job(described_class).with("InvitationMailer", "invitation", "deliver_now", any_args)
  end

  it "doesn't retry an email the SMTP server refused" do
    expect { deliver_failing_with(Net::SMTPFatalError.new("550 No such user")) }
      .to raise_error(Net::SMTPFatalError)
  end
end
