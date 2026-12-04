# Secret: `home-infra/prometheus`

**Terraform resource**:
`aws_secretsmanager_secret.this["home-infra/prometheus"]` in the root
`main.tf`, container only; values are set out of band with
`aws secretsmanager put-secret-value` (never in Terraform). Created
2026-10-27.

**Consumed by**: [`home-infra`](https://github.com/KandlerLi/home-infra)'s Ansible only (`ansible/playbooks/site.yml`'s
`pre_tasks`), which writes it into a `0400` file for the GitHub runner exporter.
Kept apart from `home-infra/monitoring` on purpose: [`k3s-apps`](https://github.com/KandlerLi/k3s-apps) reads
that whole group, and the token here is none of its business.

Until 2026-12-04 it also held `monitoring_k3s_kubelet_token`, the
homeserver Prometheus' kubelet scrape token; it went with that
Prometheus (ADR 0035).

The container starts empty. Once, before the first copy below:
```bash
aws secretsmanager put-secret-value --region eu-central-1 --secret-id home-infra/prometheus \
  --secret-string '{}' --query VersionId --output text
```

The write below merges its key into the current value, so other keys
stay. Afterwards run `site.yml`; the exporter rereads its token file on
every request, so nothing needs restarting.

## Keys

### `monitoring_github_runner_exporter_token`
Fine-grained personal access token the GitHub runner exporter reads
runner status and queued runs with. Create it under *Settings →
Developer settings → Fine-grained tokens*:

- Resource owner `KandlerLi`, expiration 1 year (GitHub preselects 30
  days).
- *Only select repositories*: exactly the repos with `runner: true` in
  [`repo-infra`](https://github.com/KandlerLi/repo-infra)'s `config.yml`.
- Repository permissions: **Administration: Read-only** (the runner
  list) and **Actions: Read-only** (queued runs). Nothing else.

Write it without it ever appearing on a command line:
```bash
read -rs 'P?token: '; echo
aws secretsmanager get-secret-value --region eu-central-1 --secret-id home-infra/prometheus \
  --query SecretString --output text \
  | P="$P" jq -c '.monitoring_github_runner_exporter_token = env.P' \
  | aws secretsmanager put-secret-value --region eu-central-1 --secret-id home-infra/prometheus \
    --secret-string file:///dev/stdin --query VersionId --output text; unset P
```
Check: `github_runner_exporter_up` is 1 for every repo.

**Rotating**: GitHub mails before the expiry. *Regenerate token* on the
same token (keeps its scope), the write above, `site.yml`,
`scripts/manage-rotation-schedule.sh`. A new runner repo also has to be
added to the token's repository list, or its `github_runner_exporter_up`
stays 0.

## Automated rotation

None: a fine-grained PAT can't be created or regenerated through the
API.
