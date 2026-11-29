Rails.application.routes.draw do
  # The domain and four subdomains (see config/initializers/hosts.rb). Route defaults set
  # the subdomain and the configured domain, so *_url helpers always point at the right host,
  # whichever host the request came in on: app_root_url → app.webhookhq.test, root_url → webhookhq.test.
  domain = Rails.configuration.x.domain

  # Health check for the load balancer, answered on every host.
  get "up" => "rails/health#show", as: :rails_health_check

  # The bare domain and www have no pages of their own: their root goes to the app's sign-in.
  # Option redirects keep the request's protocol and port (webhookhq.test:3000 in development).
  sign_in = redirect(subdomain: "app", domain: domain, path: "/sign-in", status: 302)

  # www.webhookhq.test → webhookhq.test, keeping the path.
  constraints subdomain: "www" do
    get "/", to: sign_in
    get "*path", to: redirect(subdomain: false, domain: domain)
  end

  # The bare domain: webhookhq.test
  scope constraints: { subdomain: "" }, defaults: { subdomain: false, domain: domain } do
    root to: sign_in
    # Instant bins live on the app host (they need a session for CSRF); this is the short link.
    get "new", to: redirect(subdomain: "app", domain: domain, path: "/bins/new", status: 302)
  end

  # App: app.webhookhq.test
  scope constraints: { subdomain: "app" }, defaults: { subdomain: "app", domain: domain } do
    # The web app manifest (app/views/pwa), so the app can be installed. Only the extension makes
    # it differ from an organization's URL, so it comes before those routes. No session is used.
    get "manifest.json", to: "rails/pwa#manifest", as: :pwa_manifest, format: false, defaults: { format: :json }
    devise_for :users, path: "", controllers: { registrations: "users/registrations", passwords: "users/passwords", sessions: "users/sessions",
                                                confirmations: "users/confirmations", unlocks: "users/unlocks",
                                                omniauth_callbacks: "users/omniauth_callbacks" },
                       path_names: { sign_in: "sign-in", sign_out: "sign-out", registration: "account",
                                     sign_up: "sign-up", password: "password", confirmation: "confirmation", unlock: "unlock" }
    devise_scope :user do
      get "sign-up", to: "users/registrations#new", as: :sign_up
    end
    # Signing up with GitHub, Google or Microsoft: agreeing to the terms before the account is made.
    resource :social_sign_up, only: %i[show create], path: "sign-up/continue"
    # The second step of signing in for users with two-factor authentication.
    resource :two_factor_challenge, only: %i[show create], path: "sign-in/two-factor"
    # Setting up and turning off two-factor authentication.
    resource :two_factor, only: %i[show new create destroy], path: "account/two-factor" do
      post :recovery_codes
    end
    # GitHub, Google and Microsoft accounts connected in account settings.
    resources :identities, only: :destroy, path: "account/connections"
    # Display preferences (time zone): no password needed, unlike account changes.
    resource :preferences, only: :update, path: "account/preferences"
    # Downloading your data and deleting your account (GDPR access, portability and erasure).
    get "account/export", to: "account_exports#show", as: :account_export
    get "account/delete", to: "account_deletions#new", as: :new_account_deletion
    post "account/delete", to: "account_deletions#create", as: :account_deletion
    # Emails a "set your password" link to users who signed up with GitHub, Google or Microsoft.
    post "account/password-link", to: "password_links#create", as: :password_link

    mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

    root "dashboard#show", as: :app_root

    # Instant bins without an account. Their tokens never go in a URL: the session remembers
    # them, and POST /bins/<slug>/access takes one from the token form.
    resources :bins, only: %i[new create show], param: :slug do
      resource :access, only: :create, controller: "bin_accesses"
      resources :events, only: :show, controller: "bin_events"
    end
    resources :organizations, only: %i[new create]
    # One-time setup after signing up: organization name, team size, invites (Onboarding).
    get "setup", to: "onboardings#show", as: :setup
    patch "setup", to: "onboardings#update"
    post "setup/skip", to: "onboardings#skip", as: :skip_setup

    # API for the CLI and integrations, authenticated with access tokens (Authorization: Bearer whq_...).
    namespace :api, defaults: { format: :json } do
      namespace :v1 do
        get "me", to: "me#show"
        resources :endpoints, only: %i[index show create update destroy]
        resources :events, only: %i[index show]
        resources :tunnels, only: %i[create destroy]
      end
    end

    # Invitation links: app.webhookhq.test/invitation?token=... The token is a query parameter, so
    # Rails filters it out of the request log like Devise's tokens.
    resource :invitation, only: %i[show destroy] do
      post :accept
    end
    # Joining from the app, for signed-in users whose (verified) email was invited.
    post "invitations/:id/join", to: "invitations#join", as: :join_invitation

    # Everything below belongs to an organization: app.webhookhq.test/<organization>/...
    scope ":organization_slug", as: :organization, constraints: { organization_slug: /#{Organization::SLUG_FORMAT}/ } do
      root "organizations#show"
      get "settings", to: "organizations/settings#show", as: :settings
      patch "settings", to: "organizations/settings#update"
      get "settings/delete", to: "organizations/settings#delete", as: :delete
      delete "settings", to: "organizations/settings#destroy"
      scope "settings", as: :settings do
        resources :workspaces, only: %i[index new create edit update destroy], param: :slug, controller: "organizations/workspaces"
        resources :members, only: %i[index update destroy], controller: "organizations/members"
        resources :access_tokens, only: %i[index create destroy], path: "tokens", controller: "organizations/access_tokens"
        resources :invitations, only: %i[create destroy], controller: "organizations/invitations" do
          post :resend, on: :member
        end
      end
      get ":workspace_slug", to: "workspaces#show", as: :workspace, constraints: { workspace_slug: /#{Organization::SLUG_FORMAT}/ }
      scope ":workspace_slug", as: :workspace, constraints: { workspace_slug: /#{Organization::SLUG_FORMAT}/ } do
        resources :endpoints, only: %i[new create show edit update destroy], param: :slug, controller: "workspaces/endpoints" do
          get "events/export", to: "workspaces/event_exports#show", as: :events_export, constraints: { format: /csv|json/ }  # before events/:id
          resources :events, only: :show, controller: "workspaces/events" do
            resources :deliveries, only: [], controller: "workspaces/deliveries" do
              post :retry, on: :member
            end
            resource :tunnel_replay, only: :create, controller: "workspaces/tunnel_replays"
            resource :replay, only: %i[new create], controller: "workspaces/event_replays"
          end
          resource :authentication, only: %i[update destroy], controller: "workspaces/endpoint_authentications"
          resource :response, only: %i[update destroy], controller: "workspaces/endpoint_responses"
          resource :signature, only: %i[update destroy], controller: "workspaces/endpoint_signatures"
          resources :test_events, only: %i[new create], path: "test-events", controller: "workspaces/test_events"
          resources :destinations, only: %i[create edit update destroy], controller: "workspaces/destinations" do
            post :resume, on: :member
          end
        end
      end
    end
  end

  # MCP server for coding agents: mcp.webhookhq.test/v1/mcp (Mcp::V1::ServerController). Versioned in the
  # path, so a later redesign of the tools can run beside v1 instead of breaking customers' setups.
  scope constraints: { subdomain: "mcp" }, defaults: { subdomain: "mcp", domain: domain } do
    match "v1/mcp", to: "mcp/v1/server#handle", via: %i[post get delete], as: :mcp_v1, format: false
  end

  # Ingest: in.webhookhq.test/<organization slug>/<endpoint slug>[/any/path], any HTTP method.
  scope constraints: { subdomain: "in" }, defaults: { subdomain: "in", domain: domain } do
    match ":organization_slug/:slug(/*path)", to: "ingest/webhooks#receive", via: :all, as: :ingest, format: false,
                                             constraints: { organization_slug: /[a-z0-9][a-z0-9-]*/, slug: /[a-z0-9][a-z0-9-]*/ }
  end
end
