require "resolv"

module Forwarding
  # Which addresses forwarding may connect to. Destinations are URLs customers type in, so without
  # this anyone could make our servers call internal services (the EC2 metadata endpoint at
  # 169.254.169.254, the database, localhost). The sender resolves the host itself, checks every
  # address and connects to the checked one, so DNS can't switch to a private address in between.
  # Development allows private addresses (config.x.forwarding.allow_private_addresses), so you can
  # forward to an app on your own machine.
  module Address
    BLOCKED = %w[
      0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24
      192.0.2.0/24 192.88.99.0/24 192.168.0.0/16 198.18.0.0/15 198.51.100.0/24 203.0.113.0/24 224.0.0.0/4 240.0.0.0/4
      ::/96 64:ff9b::/96 64:ff9b:1::/48 100::/64 2001::/23 2001:db8::/32 2002::/16 fc00::/7 fe80::/10 ff00::/8
    ].map { |range| IPAddr.new(range) }.freeze

    class Blocked < StandardError; end

    module_function

    def allow_private? = Rails.configuration.x.forwarding.allow_private_addresses

    def public?(ip)
      ip = IPAddr.new(ip.to_s)
      ip = ip.native if ip.ipv4_mapped?
      BLOCKED.none? { |range| range.family == ip.family && range.include?(ip) }
    rescue IPAddr::InvalidAddressError
      false
    end

    # Public: Resolves a destination's host to the address to connect to.
    #
    # host - The String host name or IP literal from the destination URL.
    #
    # Examples
    #
    #   Forwarding::Address.resolve!("hooks.example.com")
    #   # => "93.184.215.14"
    #
    # Returns the IP address String to connect to.
    # Raises Blocked if the host has no address, or any of its addresses isn't public (unless
    #   private addresses are allowed).
    def resolve!(host)
      addresses = ip_literal(host) || Resolv.getaddresses(host)
      raise Blocked, "#{host} doesn't resolve" if addresses.empty?
      return addresses.first if allow_private?

      blocked = addresses.reject { |address| public?(address) }
      raise Blocked, "#{host} resolves to a private address (#{blocked.first})" if blocked.any?

      addresses.first
    end

    # Public: Says why a host can't be used, for forms. Doesn't look anything up in DNS (names are
    # checked when sending).
    #
    # host - The String host name or IP literal.
    #
    # Examples
    #
    #   Forwarding::Address.problem_with("10.0.0.5")
    #   # => "is a private address"
    #
    # Returns the problem String, or nil when the host can be used (any non-blank host when private
    #   addresses are allowed).
    def problem_with(host)
      return "isn't a host name" if host.blank?
      return if allow_private?
      return "is a local address" if host.casecmp?("localhost") || host.downcase.end_with?(".localhost", ".local", ".internal")

      literal = ip_literal(host)
      "is a private address" if literal && !public?(literal.first)
    end

    def ip_literal(host)
      [ IPAddr.new(host.delete_prefix("[").delete_suffix("]")).to_s ]
    rescue IPAddr::InvalidAddressError
      nil
    end
  end
end
