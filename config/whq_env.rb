require "ipaddr"
require "json"
require "uri"

# WebhookHQ's environment variables. Every variable the app defines starts with WHQ_; variables
# read by Rails, Puma or Bundler under fixed names (RAILS_ENV, PORT, RAILS_MAX_THREADS...) keep
# those names. In development and test they come from .env (dotenv; .env.example lists them).
#
# Secrets are JSON objects, the way most secret managers store them, so a secret is handed to the
# app as one value: WHQ_APP_DATABASE is {"username", "password", "host", "port", "dbname"};
# OAuth apps are {"client_id", "client_secret"}. Errors never include a secret's value.
#
#   WhqEnv.fetch("DOMAIN", "localhost")            # WHQ_DOMAIN, or the default
#   WhqEnv.secret("APP_DATABASE").fetch("host", "localhost")
module WhqEnv
  module_function

  # Public: Reads a plain setting: WHQ_<name>, else the default (or the block's result, like
  # ENV.fetch).
  #
  # name - The String name without the WHQ_ prefix.
  # default - The value to use when the variable is unset (default: nil).
  #
  # Examples
  #
  #   WhqEnv.fetch("DOMAIN", "localhost")
  #   # => "localhost" (when WHQ_DOMAIN is unset)
  #
  # Returns the String value, or the default (or the block's result).
  def fetch(name, default = nil)
    ENV.fetch("WHQ_#{name}") { block_given? ? yield : default }
  end

  # Public: Reads Valkey's URL from WHQ_REDIS_URL, checked at boot: a broken one (such as the
  # unexpanded text of a deploy script) would make every request that uses Valkey fail with a 500,
  # ingest included. Raising here stops the app from booting instead, so a deploy fails its health
  # check and the running version stays.
  #
  # default - The String URL to use when WHQ_REDIS_URL is unset.
  #
  # Examples
  #
  #   WhqEnv.redis_url("redis://localhost:6379/0")
  #   # => "redis://localhost:6379/0" (when WHQ_REDIS_URL is unset)
  #
  # Returns the String URL.
  # Raises ArgumentError if it isn't a redis:// or rediss:// URL with a host (the message never
  #   includes the value, which carries the AUTH token).
  def redis_url(default)
    url = fetch("REDIS_URL", default).to_s
    uri = begin
      URI.parse(url)
    rescue URI::InvalidURIError
      nil
    end
    return url if uri && %w[redis rediss].include?(uri.scheme) && !uri.host.to_s.empty?

    raise ArgumentError, "WHQ_REDIS_URL must be a redis:// or rediss:// URL with a host, like rediss://:<token>@<host>:6379/0"
  end

  # Public: Reads a list of IP addresses or ranges (CIDR), separated by commas or spaces, checked
  # at boot like the Valkey URL.
  #
  # name - The String name without the WHQ_ prefix.
  #
  # Examples
  #
  #   WhqEnv.ip_ranges("TRUSTED_PROXIES")
  #   # => [#<IPAddr: IPv4:203.0.113.0/255.255.255.0>] (when WHQ_TRUSTED_PROXIES is "203.0.113.0/24")
  #
  # Returns an Array of IPAddr, empty when the variable is unset or empty.
  # Raises ArgumentError if an entry isn't an address or range.
  def ip_ranges(name)
    fetch(name, "").split(/[\s,]+/).reject(&:empty?).map do |range|
      IPAddr.new(range)
    rescue IPAddr::Error
      raise ArgumentError, "WHQ_#{name} must list IP addresses or ranges, like 203.0.113.0/24, separated by commas"
    end
  end

  # Public: Reads a secret, a JSON object in WHQ_<name>.
  #
  # name - The String name without the WHQ_ prefix.
  #
  # Examples
  #
  #   WhqEnv.secret("APP_DATABASE").fetch("host", "localhost")
  #   # => "localhost"
  #
  # Returns the Hash with String keys, or {} when the variable is unset or empty.
  # Raises ArgumentError if the value isn't a JSON object (the message never includes the value).
  def secret(name)
    raw = ENV["WHQ_#{name}"]
    return {} if raw.nil? || raw.strip.empty?

    value = JSON.parse(raw)
    raise ArgumentError, "WHQ_#{name} must be a JSON object, like {\"key\": \"value\"}" unless value.is_a?(Hash)

    value
  rescue JSON::ParserError
    raise ArgumentError, "WHQ_#{name} isn't valid JSON (secrets are JSON objects, like {\"key\": \"value\"})"
  end
end
