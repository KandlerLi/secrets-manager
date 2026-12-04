# Secret documentation

One file per `aws_secretsmanager_secret` container, path mirroring the
secret's own name (`home-infra/authelia` -> `home-infra/authelia.md`),
covering what its keys are, who consumes them, and exactly how to
rotate each one. See
[`home-infra-docs/docs/runbooks/rotate-secrets.md`](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/runbooks/rotate-secrets.md) for the
cross-cutting rotation categories and automated-rotation feasibility
these draw from. The actual Terraform (a single `for_each
aws_secretsmanager_secret.this` resource, one entry per secret in
`local.secrets`) lives in the root `main.tf` -- see this repo's own
`README.md`'s "Layout" for why these docs aren't split into per-secret
module directories the way they once were.

Most of these were migrated in one group at a time out of
[`terraform-state/secrets_manager.tf`](https://github.com/KandlerLi/terraform-state/blob/main/secrets_manager.tf) (see this repo's own
`README.md` for the historical migration-status table and
`removed`/`import` handoff procedure); a few are genuinely new secrets,
not migrations.

- [k3s-apps/sankey-export](k3s-apps/sankey-export.md) — the
  sankey-export CronJob's Nextcloud app password
- [k3s-apps/ghcr-pull-token](k3s-apps/ghcr-pull-token.md) — the
  account-scoped GHCR pull token for sankey-export's image (created,
  not migrated)
- [k3s-apps/bulwark](k3s-apps/bulwark.md) — Bulwark webmail's own
  Authelia OIDC client secret (created, not migrated)
- [k3s-apps/claude-code](k3s-apps/claude-code.md) — Claude Code's
  setup-token and the `claude-jobs` Nextcloud app password (created,
  not migrated, ADR 0038)
- [k3s-apps/eurooffice](k3s-apps/eurooffice.md) — the JWT secret
  between Nextcloud and Euro-Office (created, not migrated)
- [k3s-apps/nextcloud](k3s-apps/nextcloud.md) — Nextcloud-on-k3s'
  PostgreSQL and initial admin passwords (created, not migrated)
- [k3s-apps/paperless](k3s-apps/paperless.md) — Paperless-ngx's own
  Authelia OIDC client secret (created, not migrated)
- [k3s-apps/vaultwarden](k3s-apps/vaultwarden.md) — Vaultwarden's own
  Authelia OIDC client secret (created, not migrated)
- [k3s-apps/vikunja](k3s-apps/vikunja.md) — Vikunja's own Authelia
  OIDC client secret and signing secret (created, not migrated, ADR 0039)
- [k3s-apps/stalwart](k3s-apps/stalwart.md) — the Stalwart
  management-API token [`k3s-apps`](https://github.com/KandlerLi/k3s-apps)' Terraform provider
  authenticates with (created, not migrated)
- [home-infra/argocd](home-infra/argocd.md) — Argo CD's own
  Authelia OIDC client secret (created, not migrated)
- [home-infra/nextcloud-backup](home-infra/nextcloud-backup.md) — the
  restic repository password for Nextcloud's files (created, not migrated)
- [home-infra/grafana](home-infra/grafana.md) — Grafana's Authelia
  OIDC client secret (its dead admin password was removed in the same
  pass)
- [home-infra/authelia](home-infra/authelia.md) — Authelia's own
  session/storage/OIDC crypto material, plus one personal login
- [home-infra/nextcloud](home-infra/nextcloud.md) — Nextcloud's OIDC
  client secret (Ansible-consumed, not Terraform)
- [home-infra/ingress](home-infra/ingress.md) — the ACME DNS-01 IAM
  keypair (the dormant shared Basic Auth rollback credential was
  retired, not migrated)
- [home-infra/monitoring](home-infra/monitoring.md) — the SES SMTP
  identity (a derived, not chosen, password) and the ntfy topic
- [home-infra/prometheus](home-infra/prometheus.md) — the k3s kubelet
  scrape token and the GitHub runner exporter's read-only PAT
  (Ansible-consumed, not Terraform; created, not migrated)
- [renovate/github-app](renovate/github-app.md) — the GitHub App
  `renovate`'s workflow opens dependency update PRs with (created, not
  migrated)
- [home-infra/github-runner](home-infra/github-runner.md) — the
  shared GitHub Actions runner's GitHub App credentials (switched from
  a PAT 2026-09-16), read by the `k3s-bootstrap-local` scripted
  identity
- [home-infra/blocky](home-infra/blocky.md) — Blocky's own Postgres
  password
- [dyndns/fritzbox](dyndns/fritzbox.md) — the FRITZ!Box router's own
  HTTP Basic Auth credentials, the only secret here whose source root
  is [`dyndns`](https://github.com/KandlerLi/dyndns) rather than [`terraform-state`](https://github.com/KandlerLi/terraform-state)
- [fritzbox/terraform](fritzbox/terraform.md) — the dedicated FRITZ!Box
  user `KandlerLi/fritzbox`'s Terraform logs in as (TR-064)

Not a container: [outside-secrets-manager](outside-secrets-manager.md)
catalogs the credentials kept in `pass` or on paper instead, with
their rotation triggers.

Every container has `lifecycle { prevent_destroy = true }` — these are
foundational, load-bearing resources for every service migrated off
SOPS, not something a stray `terraform apply` should ever remove.
