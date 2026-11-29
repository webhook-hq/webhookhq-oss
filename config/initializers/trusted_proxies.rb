# Behind a reverse proxy or CDN, the address Rails sees is the proxy's. request.remote_ip reads
# the visitor's address from X-Forwarded-For, but only past addresses it trusts: the per-IP rate
# limits (instant bins, sign-in) and each event's sender IP depend on it. Rails trusts loopback
# and private ranges already (a proxy on the same machine or Docker network); WHQ_TRUSTED_PROXIES
# adds the public ranges of a CDN or load balancer in front (comma-separated CIDRs). Trust only
# ranges that connect to the app directly: X-Forwarded-For entries added by anyone else are
# ignored, as Rails ignores entries added by untrusted addresses.
Rails.application.config.action_dispatch.trusted_proxies = ActionDispatch::RemoteIp::TRUSTED_PROXIES + WhqEnv.ip_ranges("TRUSTED_PROXIES")
