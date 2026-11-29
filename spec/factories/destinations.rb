FactoryBot.define do
  factory :destination do
    endpoint
    organization { endpoint.organization }
    url { "https://api.example.com/webhooks" }
  end
end
