# Sign-up terms in specs: an operator's terms and privacy policy (WHQ_TERMS_URL, WHQ_PRIVACY_URL)
# for examples tagged :terms. Without the tag no terms are set, and sign-up asks for none.
module TermsHelpers
  TERMS_URL = "https://example.com/terms".freeze
  PRIVACY_URL = "https://example.com/privacy".freeze

  # Sets the operator's documents for the rest of the example.
  def set_terms(terms: TERMS_URL, privacy: PRIVACY_URL)
    allow(WhqEnv).to receive(:fetch).and_call_original
    allow(WhqEnv).to receive(:fetch).with("TERMS_URL").and_return(terms)
    allow(WhqEnv).to receive(:fetch).with("PRIVACY_URL").and_return(privacy)
  end
end

RSpec.configure do |config|
  config.include TermsHelpers
  config.before(:each, :terms) { set_terms }
end
