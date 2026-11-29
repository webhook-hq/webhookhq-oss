require "webmock/rspec"

# Specs must never make real HTTP requests. Forwarding specs stub destinations instead.
WebMock.disable_net_connect!(allow_localhost: true)
