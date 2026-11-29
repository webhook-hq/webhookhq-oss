# Rails' error pages (public/400, 404, 422 and 500.html, written by script/error_pages) and JSON
# errors, with the request id, so a customer can quote it to support (CLAUDE.md, Logging). The
# pages hold {{request_id}}, {{home_url}}, {{home_label}} and {{support_email}} where those go.
# Set as config.exceptions_app; ApplicationController uses .page for the unsupported-browser page.
#
# The pages carry their styles inline, since they must show when the app or its assets are
# broken. The app's policy (style-src 'self' plus a nonce) would block them, so each page gets its
# own policy that allows only that page's <style> block, by hash. The Content Security Policy
# middleware leaves a response alone when it already has a policy.
class ErrorPages < ActionDispatch::PublicExceptions
  PLACEHOLDER = "{{request_id}}".freeze
  POLICY_HEADER = ActionDispatch::Constants::CONTENT_SECURITY_POLICY

  # Public: Renders the error response for a failed request: an HTML page filled in by .page,
  # or a JSON body with "request_id" added.
  #
  # env - The Hash Rack environment of the failed request.
  #
  # Returns the Array Rack response: [status Integer, headers Hash, body Array of one String].
  def call(env)
    status, headers, body = super
    content_type = headers[Rack::CONTENT_TYPE].to_s
    text = body.join
    if content_type.start_with?("text/html")
      text, policy = self.class.page(text, ActionDispatch::Request.new(env))
      headers = headers.merge(POLICY_HEADER => policy)
    elsif content_type.start_with?("application/json") && text.present?
      text = JSON.generate(JSON.parse(text).merge("request_id" => env["action_dispatch.request_id"].to_s))
    end
    [ status, headers.merge(Rack::CONTENT_LENGTH => text.bytesize.to_s), [ text ] ]
  end

  # Public: Fills in an error page's placeholders for a request and builds the page's Content
  # Security Policy. The home link goes to the app's dashboard, from every host.
  #
  # html    - The String page from public/.
  # request - The ActionDispatch::Request that failed.
  #
  # Returns an Array of the String page and the String Content-Security-Policy header value.
  def self.page(html, request)
    hosts = Rails.configuration.x.hosts
    port = request.port == request.standard_port ? "" : ":#{request.port}"
    home_url = request.host == hosts.app ? "/" : "#{request.scheme}://#{hosts.app}#{port}/"
    values = { "request_id" => request.request_id.to_s, "home_url" => home_url, "home_label" => "Go to your dashboard",
               "support_email" => Rails.configuration.x.support_email }
    filled = html.gsub(/\{\{(#{values.keys.join("|")})\}\}/) { ERB::Util.html_escape(values.fetch(Regexp.last_match(1))) }
    [ filled, policy(html) ]
  end

  # Public: Builds the Content Security Policy for an error page: nothing loads, and only the
  # page's own <style> blocks apply.
  #
  # html - The String page.
  #
  # Returns the String Content-Security-Policy header value.
  def self.policy(html)
    hashes = html.scan(%r{<style>(.*?)</style>}m).map { |(css)| "'sha256-#{Digest::SHA256.base64digest(css)}'" }
    "default-src 'none'; style-src #{hashes.join(" ").presence || "'none'"}; img-src data:; base-uri 'none'; " \
      "form-action 'none'; frame-ancestors 'none'"
  end
end
