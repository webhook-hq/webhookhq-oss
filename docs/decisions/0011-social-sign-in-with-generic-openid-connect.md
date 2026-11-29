# 0011. Social sign-in with generic OpenID Connect

Status: accepted, 2026-10-26

## Context

Sign-in with GitHub, Google and Microsoft. Each provider has its own OmniAuth gem, of varying upkeep.

## Decision

Google and Microsoft use one generic OpenID Connect strategy (omniauth_openid_connect), so adding a provider is configuration. GitHub uses omniauth-github over OAuth 2.0, because it has no OpenID Connect sign-in that returns the user's email. Accounts link only by an email the provider has verified.

## Consequences

Fewer gems, and another OpenID Connect provider is configuration, not code. Each provider's credentials are a JSON secret (`WHQ_<PROVIDER>_OAUTH`); a provider without one shows no button.

## Revisit if

GitHub adds OpenID Connect sign-in with email.
