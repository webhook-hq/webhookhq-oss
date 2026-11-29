# Security

## Reporting a vulnerability

Please report it privately through GitHub: **Security → Report a vulnerability** on this repository ([direct link](https://github.com/webhook-hq/webhookhq-oss/security/advisories/new)). Say what you found, how to reproduce it, and what it lets someone do. Only the maintainers see the report, and we work on the fix with you there. If you can't use GitHub, email **support@webhookhq.dev** with "Security" in the subject.

Don't open a public issue, pull request or discussion for a vulnerability, and don't share it elsewhere until it's fixed.

We acknowledge every report within 3 business days, keep you updated while we work on it, and credit you in the advisory and release notes if you'd like.

## Scope

This repository: the WebhookHQ app, its Docker image and `compose.yaml`. For the `whq` command-line tool, report it the same way on [webhook-hq/whq-cli](https://github.com/webhook-hq/whq-cli).

When testing, use an installation of your own: never access other people's data, and don't run tests that degrade a service for others.
