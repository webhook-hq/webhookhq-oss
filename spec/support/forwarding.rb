# Destinations' host names resolve to a public address without real DNS (WebMock stubs the HTTP).
RSpec.configure do |config|
  config.before { allow(Resolv).to receive(:getaddresses).and_return([ "93.184.215.14" ]) }
end
