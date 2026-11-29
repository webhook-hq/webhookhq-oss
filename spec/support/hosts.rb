# Request specs run against the bare domain (root_host) unless they switch with host!(app_host) etc.
module HostHelpers
  def root_host = Rails.configuration.x.hosts.root
  def app_host = Rails.configuration.x.hosts.app
  def ingest_host = Rails.configuration.x.hosts.ingest
  def www_host = Rails.configuration.x.hosts.www
  def mcp_host = Rails.configuration.x.hosts.mcp
end

RSpec.configure do |config|
  config.include HostHelpers, type: :request
  config.before(type: :request) { host! root_host }
end
