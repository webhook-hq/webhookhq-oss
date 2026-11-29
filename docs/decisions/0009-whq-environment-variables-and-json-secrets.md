# 0009. `WHQ_` environment variables and JSON secrets, no Rails credentials

Status: accepted, 2026-10-26 (JSON secrets 2026-10-30)

## Context

Rails credentials keep encrypted secrets in the repository behind a master key that has to be shared and rotated, which doesn't work for an app that every installation configures for itself. Secret managers commonly store secrets as JSON objects, and managed databases generate their credentials in that form.

## Decision

All settings and secrets come from environment variables, read through `WhqEnv` (`config/whq_env.rb`). Variables the app defines start with `WHQ_`; secrets are JSON objects (`WHQ_APP_DATABASE` takes a database secret of `host`, `port`, `username`, `password`, `dbname` as is). Development and test load `.env` with dotenv; production gets the variables from its environment (with docker compose, `.env` and `compose.yaml`). There are no Rails credentials: Active Record encryption keys are derived from the secret key base.

## Consequences

One place to look for every setting, and no master key. `.env.example` lists every variable (`bin/conventions` checks it). The secret key base must never change, or encrypted data becomes unreadable.

## Revisit if

We need to rotate encryption keys independently of the secret key base.
