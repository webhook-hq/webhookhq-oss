require "net/http"

module Forwarding
  # Sends one forwarded request and reports what happened. Never raises for the destination's
  # failures (refused connections, TLS errors, timeouts, private addresses): they're results.
  # Redirects aren't followed. Only the first BODY_LIMIT bytes of the response are read.
  module Client
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 10
    WRITE_TIMEOUT = 10
    BODY_LIMIT = 16.kilobytes
    USER_AGENT = "WebhookHQ/1.0 (+https://github.com/webhook-hq/webhookhq-oss)".freeze

    # Public: The outcome of one delivery attempt. error is the text shown on the event page (it
    # can name the host); error_class is what the log line says, since logs never carry
    # customers' URLs.
    Result = Data.define(:status, :headers, :body, :duration_ms, :error, :retry_after, :error_class) do
      # Public: Builds a result; error_class is optional.
      #
      # error_class - The String class name of the error, or nil (default: nil).
      def initialize(error_class: nil, **) = super

      # Public: Tells whether the destination answered 2xx.
      #
      # Returns true or false.
      def success? = status.to_i.between?(200, 299)
    end

    module_function

    def deliver(request)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response, body = perform(request)
      result(started, status: response.code.to_i, headers: response.each_header.to_h.first(50).to_h, body:,
                      retry_after: retry_after(response["Retry-After"]))
    rescue Address::Blocked => e
      result(started, error: "Blocked: #{e.message}", error_class: e.class.name)
    rescue Net::OpenTimeout => e
      result(started, error: "Timed out connecting after #{OPEN_TIMEOUT} s", error_class: e.class.name)
    rescue Net::ReadTimeout, Net::WriteTimeout => e
      result(started, error: "Timed out waiting for a response after #{READ_TIMEOUT} s", error_class: e.class.name)
    rescue OpenSSL::SSL::SSLError => e
      result(started, error: "TLS error: #{e.message.first(200)}", error_class: e.class.name)
    rescue SocketError, SystemCallError, IOError, EOFError, Net::HTTPBadResponse, Zlib::Error => e
      result(started, error: "#{e.class.name.demodulize}: #{e.message.first(200)}", error_class: e.class.name)
    end

    def perform(request)
      uri = request.uri
      http = Net::HTTP.new(uri.host, uri.port)
      http.ipaddr = Address.resolve!(uri.host)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout, http.read_timeout, http.write_timeout = OPEN_TIMEOUT, READ_TIMEOUT, WRITE_TIMEOUT
      http.max_retries = 0

      http.start do
        http.request(build(request)) do |response|
          return [ response, read_limited(response) ]
        end
      end
    end

    def build(request)
      body = request.body.to_s
      net_request = Net::HTTPGenericRequest.new(request.method, !body.empty?, request.method != "HEAD",
                                                request.uri.request_uri, { "User-Agent" => USER_AGENT })
      request.headers.each { |name, value| net_request[name] = value.to_s }
      net_request.basic_auth(URI.decode_www_form_component(request.uri.user), URI.decode_www_form_component(request.uri.password.to_s)) if request.uri.user
      net_request.body = body unless body.empty?
      net_request
    end

    def read_limited(response)
      body = +""
      response.read_body do |chunk|
        body << chunk.byteslice(0, BODY_LIMIT - body.bytesize)
        break if body.bytesize >= BODY_LIMIT
      end
      text(body)
    end

    # Public: Makes a response body storable as JSON text: invalid UTF-8 (binary, or a character
    # cut at the limit) is replaced and NUL bytes are removed.
    #
    # body - The String response body as read.
    #
    # Returns the UTF-8 String.
    def text(body) = body.force_encoding(Encoding::UTF_8).scrub("\uFFFD").delete("\u0000")

    # Public: Reads a Retry-After header, in seconds or as an HTTP date, capped at an hour.
    #
    # value - The String header value, or nil.
    #
    # Examples
    #
    #   Forwarding::Client.retry_after("120")
    #   # => 120
    #
    # Returns the Integer number of seconds (0 to 3600), or nil when it's missing or unreadable.
    def retry_after(value)
      return if value.blank?

      seconds = value.match?(/\A\d+\z/) ? value.to_i : (Time.httpdate(value) - Time.current).to_i
      seconds.clamp(0, 3600)
    rescue ArgumentError
      nil
    end

    # Public: Builds an attempt's Result, timing it from when it started.
    #
    # started     - The Float monotonic clock reading when the attempt began.
    # status      - The Integer HTTP status, or nil when there was no answer (default: nil).
    # headers     - The Hash of response headers (default: {}).
    # body        - The String response body, or nil (default: nil).
    # error       - The String error shown on the event page, or nil (default: nil).
    # retry_after - The Integer seconds the destination asked to wait, or nil (default: nil).
    # error_class - The String class name of the error, for the log line, or nil (default: nil).
    #
    # Returns a Result.
    def result(started, status: nil, headers: {}, body: nil, error: nil, retry_after: nil, error_class: nil)
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      Result.new(status:, headers:, body:, duration_ms:, error:, retry_after:, error_class:)
    end
  end
end
