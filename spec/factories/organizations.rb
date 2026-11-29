FactoryBot.define do
  factory :organization do
    sequence(:name) { |n| "Acme #{n}" }
    sequence(:slug) { |n| "acme-#{n}" }
  end

  factory :membership do
    organization
    user
    role { "owner" }
  end

  factory :workspace do
    organization
    sequence(:name) { |n| "Workspace #{n}" }
  end
end

FactoryBot.define do
  factory :invitation do
    organization
    sequence(:email) { |n| "invitee#{n}@example.com" }
    role { "member" }
  end
end

FactoryBot.define do
  factory :access_token do
    organization
    sequence(:name) { |n| "Token #{n}" }
  end
end

FactoryBot.define do
  factory :endpoint do
    workspace
    organization { workspace.organization }
    sequence(:name) { |n| "Endpoint #{n}" }
  end
end

FactoryBot.define do
  factory :event do
    endpoint
    organization { endpoint.organization }
    workspace_id { endpoint.workspace_id }
    http_method { "POST" }
    received_at { Time.current }
    content_type { "application/json" }
    body { '{"type":"invoice.paid","amount":4900}' }
    body_size { body.to_s.bytesize }
    headers { { "Content-Type" => "application/json", "Stripe-Signature" => "t=1,v1=abc" } }
  end
end
