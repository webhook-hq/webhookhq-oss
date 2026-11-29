# Answers the checks providers make before they send webhooks to a URL, with nothing to set
# up: they're recognised from the request alone. Without these, providers like
# Slack refuse to save the URL. The webhook is still stored like any other.
#   Slack           POST {"type":"url_verification","challenge":"..."}  → the challenge
#   Microsoft Graph ?validationToken=...                                → the token
#   Meta, Strava    GET ?hub.mode=subscribe&hub.challenge=...           → the challenge
#   Dropbox         GET ?challenge=...                                  → the challenge
#   Okta            GET with X-Okta-Verification-Challenge              → {"verification": ...}
module VerificationHandshake
  MAX_LENGTH = 1_000 # longer values aren't challenges

  Reply = Data.define(:status, :content_type, :body)

  module_function

  def reply(request)
    query = request.query_parameters
    if (token = query["validationToken"]) then text(token)
    elsif request.get? && query["hub.mode"] == "subscribe" && query["hub.challenge"] then text(query["hub.challenge"])
    elsif request.get? && query["challenge"] then text(query["challenge"])
    elsif request.get? && (okta = request.headers["X-Okta-Verification-Challenge"]) then json(verification: okta)
    elsif request.post? then slack(request.raw_post.to_s)
    end
  end

  # Internal: Answers Slack's url_verification. Only bodies that mention url_verification are
  # parsed, so ordinary webhooks cost nothing.
  #
  # body - The raw request body String.
  #
  # Returns a Reply with the challenge, or nil when it isn't Slack's check.
  def slack(body)
    return unless body.include?("url_verification") && body.bytesize < 10_000

    json = JSON.parse(body)
    text(json["challenge"]) if json.is_a?(Hash) && json["type"] == "url_verification" && json["challenge"].is_a?(String)
  rescue JSON::ParserError
    nil
  end

  def text(value) = (Reply.new(status: 200, content_type: "text/plain", body: value.to_s) if value.to_s.length.between?(1, MAX_LENGTH))
  def json(payload) = (Reply.new(status: 200, content_type: "application/json", body: payload.to_json) if payload.values.first.to_s.length <= MAX_LENGTH)
end
