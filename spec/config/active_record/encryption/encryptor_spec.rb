require "rails_helper"

# Guards the encryption keys setup (config/initializers/active_record_encryption.rb): keys are
# derived from secret_key_base, with no Rails credentials.
RSpec.describe ActiveRecord::Encryption::Encryptor do
  it "round-trips a secret with the configured keys" do
    encryptor = described_class.new

    expect(encryptor.decrypt(encryptor.encrypt("whsec_test"))).to eq("whsec_test")
  end

  it "derives the primary key from secret_key_base" do
    expected = Rails.application.key_generator.generate_key("active_record_encryption/primary_key", 32).unpack1("H*")

    expect(ActiveRecord::Encryption.config.primary_key).to eq(expected)
  end
end
