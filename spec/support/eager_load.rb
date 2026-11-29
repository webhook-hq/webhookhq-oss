# Load every class and the routes before the first example, as CI does (config.eager_load).
# rate_limit keeps the store it's given when its controller loads, so a controller first loaded
# inside a spec that swaps Rails.cache for a MemoryStore would keep that store, and its counts,
# for the rest of the run. Rails 8 draws routes lazily, on the first request, and Devise tells
# OmniAuth its callback path while drawing them: without this, a run whose first request is an
# OmniAuth callback reaches the controller with no `omniauth.auth`.
RSpec.configure do |config|
  config.before(:suite) do
    Rails.application.eager_load! unless Rails.application.config.eager_load
    Rails.application.reload_routes_unless_loaded
  end
end
