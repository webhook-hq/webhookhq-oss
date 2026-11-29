# Be sure to restart your server when you modify this file.

# Application-wide Content Security Policy. Only our own scripts and styles run,
# inline scripts and Ant Design's runtime styles need the nonce, and no site can frame the app.
# When adding sign-in with GitHub, Google or Microsoft, allow their avatar hosts in img_src.
# See https://guides.rubyonrails.org/security.html#content-security-policy-header
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src     :self
    policy.base_uri        :self
    policy.connect_src     :self
    policy.font_src        :self, :data
    policy.img_src         :self, :data
    policy.object_src      :none
    policy.script_src      :self, COLOR_SCHEME_SCRIPT_HASH
    policy.style_src       :self
    policy.frame_ancestors :none

    # In development Rails proxies Vite's assets same-origin (/vite-dev), so only the hot-reload
    # WebSocket (pinned to localhost in vite.config.ts) and Vite's injected styles need allowing.
    if Rails.env.development?
      # Vite's live reload: ws://, or wss:// when bin/dev --ssl serves https.
      policy.connect_src(*policy.connect_src, "ws://#{ViteRuby.config.host_with_port}", "wss://#{ViteRuby.config.host_with_port}")
      policy.style_src(*policy.style_src, :unsafe_inline)
      # letter_opener_web (/letter_opener) shows each email in a same-origin iframe, with an
      # inline script that makes the email's links open outside it.
      policy.frame_ancestors :self
      policy.script_src(*policy.script_src, "'sha256-LZ4JgWLu9CKG02bMkHBOjNGWqACPLP+Sm9GfBBHUP4M='")
    end
  end

  # In the app, one random nonce per session: Turbo swaps pages without
  # reloading the document, so the policy from the first page load stays in force for later
  # pages. Other hosts get a fresh nonce per request instead, so they never need a session cookie.
  config.content_security_policy_nonce_generator = lambda do |request|
    if request.subdomain == "app"
      request.session[:csp_nonce] ||= SecureRandom.base64(16)
    else
      SecureRandom.base64(16)
    end
  end

  # In development Vite injects <style> tags without a nonce, and browsers ignore 'unsafe-inline'
  # when a nonce is present, so only scripts get one there.
  config.content_security_policy_nonce_directives = Rails.env.development? ? %w[script-src] : %w[script-src style-src]
end
