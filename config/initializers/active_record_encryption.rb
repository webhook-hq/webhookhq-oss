# Active Record encryption keys (TOTP secrets, and later endpoint signing secrets) are derived
# from secret_key_base, so the app has a single secret: SECRET_KEY_BASE in production,
# tmp/local_secret.txt in development and test. No Rails credentials.
#
# Changing secret_key_base changes these keys, and data encrypted with the old ones can't be
# read. To rotate it, first re-encrypt with both keys available (previous: in this config).
key_generator = Rails.application.key_generator
derive = ->(name) { key_generator.generate_key("active_record_encryption/#{name}", 32).unpack1("H*") }

Rails.application.config.active_record.encryption.tap do |encryption|
  encryption.primary_key = derive.("primary_key")
  encryption.deterministic_key = derive.("deterministic_key")
  encryption.key_derivation_salt = derive.("key_derivation_salt")
end
