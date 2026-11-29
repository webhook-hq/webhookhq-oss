require "rails_helper"

RSpec.describe Consent do
  let(:user) { create(:user) }
  let(:request) { ActionDispatch::TestRequest.create("REMOTE_ADDR" => "203.0.113.7", "HTTP_USER_AGENT" => "A" * 400) }

  def consent = user.consents.create!(described_class.sign_up_terms(request))

  describe "immutability", :terms do
    it "can't be changed" do
      expect { consent.update!(text: "I agree to nothing.") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "can't be deleted" do
      expect { consent.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "stays when its user is deleted" do
      kept = consent
      user.destroy!

      expect(described_class.find(kept.id).user_id).to eq(user.id)
    end
  end

  it "keeps the words verbatim, as the page shows them, and the documents' URLs", :terms do
    expect(consent).to have_attributes(text: ConsentWording.sign_up_terms,
                                       documents: { "terms" => TermsHelpers::TERMS_URL, "privacy" => TermsHelpers::PRIVACY_URL })
  end

  it "keeps where it came from, with the user agent truncated", :terms do
    expect(consent).to have_attributes(ip_address: "203.0.113.7", user_agent: "A" * 255)
  end

  it "asks for no terms without WHQ_TERMS_URL" do
    expect([ described_class.terms_required?, described_class.documents ]).to eq([ false, {} ])
  end

  it "ignores a privacy policy without terms" do
    set_terms(terms: nil)

    expect(described_class.documents).to eq({})
  end

  it "covers only the terms when no privacy policy is set" do
    set_terms(privacy: "")

    expect([ described_class.terms_required?, described_class.documents ]).to eq([ true, { "terms" => TermsHelpers::TERMS_URL } ])
  end
end
