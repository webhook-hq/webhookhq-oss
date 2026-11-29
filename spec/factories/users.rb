FactoryBot.define do
  factory :user do
    name { "Priya Raman" }
    sequence(:email) { |n| "user#{n}@example.com" }
    password { "correct horse battery staple" }
    confirmed_at { Time.current }

    trait :unconfirmed do
      confirmed_at { nil }
    end

    # Two-factor authentication on, with recovery codes in `recovery_codes`.
    trait :two_factor do
      transient { recovery_codes { [] } }

      after(:create) do |user, context|
        user.prepare_two_factor!
        context.recovery_codes.replace(user.enable_two_factor!(ROTP::TOTP.new(user.otp_secret).now))
        user.update_column(:otp_consumed_timestep, nil) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end
