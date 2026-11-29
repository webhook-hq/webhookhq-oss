# Live updates (Turbo Streams over Action Cable) and CLI tunnels. Signed-in users are identified
# from the same Devise session as the app; the CLI connects with an access token
# ("Authorization: Bearer whq_..."), which is what TunnelChannel needs. Anonymous visitors
# connect too, for instant bins and shared pages. A stream can only be followed with its signed
# name, rendered only on pages the viewer may see, so connecting alone reveals nothing.
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user, :access_token

    def connect
      self.access_token = token_from_header
      self.current_user = access_token&.user || env["warden"]&.user(:user)
    end

    private

    def token_from_header
      raw = request.authorization.to_s[/\ABearer (\S+)\z/, 1]
      raw && AccessToken.authenticate(raw)
    end
  end
end
