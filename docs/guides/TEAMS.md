# Teams and access

Your organization holds the members and the workspaces; workspaces hold the endpoints. This page covers who can change what, how people join, and how to give the CLI and scripts access.

## Organizations and workspaces

An **organization** is your company or team. It has the members, and its slug starts every endpoint URL (`in.localhost:8080/acme/…`). One account can belong to several organizations, and anyone can create more; switch between them from the organization menu.

A **workspace** groups endpoints, like "Production" and "Staging". Every organization starts with a Default workspace. Owners and admins create more on the **Workspaces** tab, as many as you need.

## Roles

Each member has one role in the organization, and every member can open every workspace:

| Role | Can |
|---|---|
| Owner | Everything, including managing other owners and deleting the organization |
| Admin | Everything a member can, plus manage members, invitations, workspaces, service tokens and the organization's settings |
| Member | Create and change endpoints, destinations and secrets; replay webhooks and send test events; create personal access tokens |

Every change is recorded in the audit trail with who made it.

## Invite people

On the **Members** tab, use **Invite someone**: enter their email, pick a role and click **Send invitation**. They get an email with a link that works for that address only, for 7 days; people who sign up from it join your organization directly. Pending invitations can be resent or revoked. There's no limit on members.

When you sign up, the setup step also lets you invite teammates straight away.

## Access tokens

The [CLI](../CLI.md), the [API](../API.md) and the [MCP server](../MCP.md) sign in with access tokens, not a password. Create one on the **Access tokens** tab:

- **Personal**: acts as you, with your role, and sees every workspace of the organization. Deleted if you leave the organization.
- **Service**: belongs to the organization, for CI and servers, and keeps working when people leave. Only owners and admins can create them.

Give it a name ("MacBook", "GitHub Actions"), choose when it expires (30 days, 90 days, 1 year or never), and click **Create token**. The token starts with `whq_` and is shown once, right after you create it. The list shows when each token was last used. **Revoke** a token you no longer use, or one on a lost laptop: anything using it stops working at once.

```sh
whq login              # paste whq_... when asked
export WHQ_TOKEN=whq_… # or set it in CI instead
```

## Two-factor authentication

In **Account settings**, open **Two-factor authentication** and click **Set up two-factor authentication**. Scan the QR code with an authenticator app (1Password, Google Authenticator, Authy), enter the 6-digit code it shows, and save the ten one-time recovery codes for a lost phone.

From then on, signing in asks for a code after your password or after signing in with GitHub. Too many wrong codes lock the account, and resetting your password doesn't skip the code. **Get new recovery codes** replaces the old ones; turning two-factor off needs a current code and your password.
