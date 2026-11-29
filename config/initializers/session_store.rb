# The session cookie has no domain attribute, so it's host-only: browsers send it to
# app.webhookhq.test and never to the bare domain or to ingest.
Rails.application.config.session_store :cookie_store, key: "_webhookhq_session", same_site: :lax
