# Secrets Manager

Owns the `aws_secretsmanager_secret` **containers** for this workspace —
name, description, recovery window, and `lifecycle { prevent_destroy = true }`
only, never a value. Real secret material is set out-of-band via
`aws secretsmanager put-secret-value` (the same way SOPS kept it out of
plaintext git); there is no `aws_secretsmanager_secret_version` resource
anywhere here.

Bootstrap-category by origin (created by the same SOPS-to-Secrets-Manager
cutover as [`terraform-state`](https://github.com/KandlerLi/terraform-state)/[`k3s-bootstrap`](https://github.com/KandlerLi/k3s-bootstrap)), but
**CI-applied since 2026-09-13**, unlike those two — it doesn't share
their self-escalation risk. It never touches IAM at all; `julian`'s own
read/write grant on every secret lives entirely in
[`terraform-state/operator.tf`](https://github.com/KandlerLi/terraform-state/blob/main/operator.tf), deliberately kept out of this
repo (see "IAM grants live in terraform-state, not here" below). It only
ever creates empty `aws_secretsmanager_secret` containers — no
`GetSecretValue`/`PutSecretValue`/`DeleteSecret` anywhere in its
Terraform. Its own CI role ([`repo-infra/aws_policies.tf`](https://github.com/KandlerLi/repo-infra/blob/main/aws_policies.tf)) is
scoped to exactly `CreateSecret`/`DescribeSecret` on the name prefixes
it already manages — a compromised run can create a bogus empty
container at worst, never read or write an actual secret value.

Moved from `bootstrap/` to `aws/` locally the same day, once the
CI-apply change made it fit `aws/`'s own grouping criterion (real AWS
resources, Terraform-managed, CI-applied) better than `bootstrap/`'s —
no GitHub-side rename, this is purely local directory grouping.

## Why a separate root

These containers were created by the SOPS-to-AWS-Secrets-Manager cutover in
[`terraform-state/secrets_manager.tf`](https://github.com/KandlerLi/terraform-state/blob/main/secrets_manager.tf). They're being migrated here
one secret at a time so the secrets concern is cleanly separable from the
state-bucket bootstrap concern and can grow its own per-secret documentation
and rotation tooling without bloating `terraform-state`.

## Layout

Every secret is one entry in the `local.secrets` map (name -> description)
in the root `main.tf`, feeding a single `for_each aws_secretsmanager_secret.this`
resource -- collapsed 2026-09-22 (ponytail-audit) from 14 near-identical
one-resource module directories, each just this same resource wrapped
in its own `main.tf`. Each secret's own doc (keys, consumers, rotation)
lives at `runbooks/<owning-repo>/<service>.md` -- flattened the same
day from `secrets/<owning-repo>/<service>/README.md`, once the
directory held nothing but that one file.

### Collapsing the per-secret modules (2026-09-22)

Each of the 14 modules held exactly one `aws_secretsmanager_secret`
resource, identical in shape (name/description/`recovery_window_in_days
= 7`/`prevent_destroy`), differing only in the two string values --
found via a ponytail-audit pass. Collapsed into the single `for_each`
resource above with one `moved` block per secret
(`module.<name>.aws_secretsmanager_secret.this` ->
`aws_secretsmanager_secret.this["<key>"]`), a within-state address
change with no API call and `prevent_destroy` untouched throughout --
verified via a CI plan showing **0 to add, 0 to change, 0 to
destroy**, only "moved" notices, before merging. Each `moved` block
follows the same "safe to remove once no state predates it" rule as
the older bare-resource -> module one already here.

## Backend

```text
bucket: jkandler-terraform-state
key:    secrets-manager/terraform.tfstate
region: eu-central-1
```

## Apply model

**CI-applied on merge, same as [`k3s-apps`](https://github.com/KandlerLi/k3s-apps)** — PR review is the
gate, `.github/workflows/apply.yml` runs `terraform apply` via this
repo's own dedicated OIDC role (`secrets-manager-github-actions`,
[`repo-infra/aws_policies.tf`](https://github.com/KandlerLi/repo-infra/blob/main/aws_policies.tf)). No `scripts/roll-out.sh` any
more — retired 2026-09-13 once CI took over the routine path, the same
way no such script ever existed for `k3s-apps` once its own CI landed
(this workspace's convention is not to keep a maintained local-apply
script around once CI covers the same ground, matching how
[`dyndns`](https://github.com/KandlerLi/dyndns)'s own `protect-repository.sh` was deleted outright rather
than kept as a documented exception). A genuine emergency can still
fall back to plain local `terraform init/plan/apply` as root — just not
a routine, scripted path.

`julian`'s own operator policy is still deliberately scoped to
`repo-infra/*` state only and cannot touch this root's state (ADR
0018's self-escalation guarantee) — that constraint is about `julian`
specifically, not about CI existing. This root's own CI role is a
separate, narrowly-scoped identity with no relationship to `julian`'s
own permissions at all.

## IAM grants live in `terraform-state`, not here

`julian`'s `GetSecretValue`/`DescribeSecret`/`PutSecretValue` grant on
every container is a statement in
[`terraform-state/operator.tf`](https://github.com/KandlerLi/terraform-state/blob/main/operator.tf)'s `terraform-operator` policy,
next to the rest of `julian`'s operator permissions — it did **not**
move here with the containers. Every container is covered there by a
wildcard ARN string (`...:secret:<name>-*`), and so is
`k3s_bootstrap_local.tf`'s `ReadGithubRunnerSecret` statement for
`home-infra/github-runner`.

Consumers ([`k3s-apps/secrets.tf`](https://github.com/KandlerLi/k3s-apps/blob/main/secrets.tf), [`k3s-bootstrap/secrets.tf`](https://github.com/KandlerLi/k3s-bootstrap/blob/main/secrets.tf),
[`home-infra`](https://github.com/KandlerLi/home-infra)'s Ansible) and the
[`repo-infra/aws_policies.tf`](https://github.com/KandlerLi/repo-infra/blob/main/aws_policies.tf) CI grants all reference secrets **by
name / ARN-pattern string**, never by Terraform resource reference — they
needed **zero changes** when secrets migrated here.

A third location, distinct from both of the above: **this repo's own**
CI role's grant (`CreateSecret`/`DescribeSecret`, not `GetSecretValue`/
`PutSecretValue`) also lives in [`repo-infra/aws_policies.tf`](https://github.com/KandlerLi/repo-infra/blob/main/aws_policies.tf), not
here — same convention every other repo's CI permissions already
follow.

## Adding a genuinely new secret (not a migration)

Add one entry to `local.secrets` in the root `main.tf` (name and
description) — the `for_each` creates the container on the next
apply, no `import` needed since nothing exists elsewhere for it. Add
`runbooks/<repo>/<service>.md` alongside every other secret's own
doc. See `k3s-apps/bulwark`/`k3s-apps/stalwart` for real examples.

## Per-secret migration procedure (the no-destroy handoff)

**Historical** — this campaign (moving every secret out of
[`terraform-state`](https://github.com/KandlerLi/terraform-state)) finished 2026-09-12; see "Migration
status" below. Kept as a faithful record of what was actually done,
including its own now-superseded per-secret-module shape (collapsed
into the single `for_each` resource in 2026-09-22's ponytail-audit
pass — see "Layout" above) — not a template to follow for a future
migration, which would need adapting to today's shape first.

Followed the ADR 0006 / ADR 0010 pattern (the `aws-account-bootstrap` →
`repo-infra` handoff; real `removed`-side example in [`dyndns`](https://github.com/KandlerLi/dyndns) commit
`d8d6541`). Per secret:

**Phase A — this root gains ownership (nothing removed yet):**
1. Create `secrets/<repo>/<service>/main.tf`: the
   `resource "aws_secretsmanager_secret" "this"` (name/description/
   recovery-window copied **verbatim** from `terraform-state` so the
   import is zero-diff; keep `lifecycle { prevent_destroy = true }`) plus
   an `output "arn"`. Also add `secrets/<repo>/<service>/README.md` (move
   it from `secrets/<repo>/<service>.md`).
2. Root `main.tf`: add `module "<name>" { source = "./secrets/<repo>/<service>" }`
   plus a **transient** `import { to = module.<name>.aws_secretsmanager_secret.this, id = "<full ARN>" }`
   block. The import ID must be the **ARN**, not the secret name (AWS
   provider v6 rejects the name); get it with
   `aws secretsmanager describe-secret --secret-id <name> --query ARN --output text`.
3. Open a PR — `checks.yml`'s plan job must show exactly
   `1 to import, 0 to add/change/destroy`. Merge (CI applies). Delete
   the `import` block in a follow-up PR; its own plan job → "No
   changes."

**Phase B — `terraform-state` relinquishes (only after A is verified):**
4. In [`terraform-state`](https://github.com/KandlerLi/terraform-state): replace the `resource` block with
   `removed { from = aws_secretsmanager_secret.X; lifecycle { destroy = false } }`
   (this side stays committed for the whole campaign). Same commit: in
   `operator.tf`'s `ManageSecretsManagerSecrets`, move that secret's line
   from the resource-reference group to the wildcard-ARN-string group
   (`...:secret:<name>-*`) — the ARN coverage is continuous, so `julian`
   never loses access; a leftover `.arn` reference would also fail
   `terraform validate`. For `github-runner` do the same in
   `k3s_bootstrap_local.tf`'s `ReadGithubRunnerSecret` statement.
5. `terraform plan` in `terraform-state` → the secret leaves state with
   an explicit **"will not be destroyed"** line, **`0 to destroy`**, and
   an in-place policy update (one ref → one string). Any proposed secret
   destroy is a STOP condition. `terraform apply`.

**Phase C — verify no gap:**
6. "No changes" plans in both bootstrap roots; a clean plan in the
   consuming root ([`k3s-apps`](https://github.com/KandlerLi/k3s-apps), or `ansible-playbook ... --check`
   for `home-infra/nextcloud`, or a [`k3s-bootstrap`](https://github.com/KandlerLi/k3s-bootstrap) plan for
   `home-infra/github-runner`); a real `aws secretsmanager get-secret-value`
   as `julian`'s own credentials.

`prevent_destroy` ↔ `removed { destroy = false }`: benign. The `removed`
block's `lifecycle` accepts only `destroy`; `prevent_destroy` vanishes with
the `resource` block, which is safe **because** `destroy = false` means
Terraform drops the resource from state with no delete API call. Never write
`removed {}` without `lifecycle { destroy = false }`.

## Migration status

| Secret | Migrated | Notes |
|---|---|---|
| `k3s-apps/sankey-export` | **yes (2026-09-10, pilot)** | value also rotated end-to-end via [`k3s-apps/scripts/rotate-sankey-export-app-password.sh`](https://github.com/KandlerLi/k3s-apps/blob/main/scripts/rotate-sankey-export-app-password.sh) |
| `home-infra/grafana` | **yes (2026-09-10)** | `monitoring_grafana_admin_password` retired in the same pass (dead — Grafana native login disabled); only the OIDC client secret remains |
| `home-infra/ingress` | **yes (2026-09-11)** | `shared_ingress_auth_password(_hash)` retired in the same pass, not migrated — see that group's README |
| `home-infra/monitoring` | **yes (2026-09-11)** | dual consumer — Terraform (`k3s-apps`) and Ansible plan/lookup both verified clean |
| `home-infra/nextcloud` | **yes (2026-09-11)** | Ansible-only consumer, verified via a direct lookup test |
| `home-infra/github-runner` | **yes (2026-09-12)** | also switched the `k3s-bootstrap-local` grant to a wildcard string |
| `dyndns/fritzbox` | **yes (2026-09-12)** | the one group whose source root isn't [`terraform-state`](https://github.com/KandlerLi/terraform-state) — see below |
| `home-infra/blocky` | **yes (2026-09-12)** | + rotation automation (increment 2, lives in [`k3s-apps`](https://github.com/KandlerLi/k3s-apps)) |
| `home-infra/authelia` | **yes (2026-09-12)** | last group — 9 keys, highest blast radius |

`k3s-apps/ghcr-pull-token` isn't in this table — it's a genuinely new
secret, not a migration (split out of the since-retired
`home-infra/home-agent` 2026-09-12; see `runbooks/k3s-apps/ghcr-pull-token.md`).

`dyndns/fritzbox` didn't come from `[`terraform-state`](https://github.com/KandlerLi/terraform-state)/
secrets_manager.tf` at all — it was created directly in [`dyndns`](https://github.com/KandlerLi/dyndns)
(a real CI/PR-gated repo), the first and so far only secret in this
campaign with that shape. Same no-destroy handoff, just with the
"source relinquishes" half going through a normal [`dyndns`](https://github.com/KandlerLi/dyndns) PR
([#26](https://github.com/KandlerLi/dyndns/pull/26)) instead of a
direct local apply — and its `removed` block lives there permanently,
not in [`terraform-state`](https://github.com/KandlerLi/terraform-state), so it was outside the final-sweep
count below.

**Final sweep done, 2026-09-12**: all 10 original groups (everything
except `dyndns/fritzbox`, which relinquishes in [`dyndns`](https://github.com/KandlerLi/dyndns) itself)
migrated and stable — [`terraform-state/secrets_manager.tf`](https://github.com/KandlerLi/terraform-state/blob/main/secrets_manager.tf)
and all 10 `removed` blocks it held are deleted outright.
`operator.tf`'s `ManageSecretsManagerSecrets` statement stays
permanently, exactly as anticipated: `julian`'s read/write grant on
these secrets doesn't move with the container between repos, so it
remains 10 wildcard ARN strings there regardless of which repo owns
each container (collapsing `...:secret:home-infra/*` /
`...:secret:k3s-apps/*` into two was considered and declined — the
per-secret entries are more legible and cost nothing extra).

## Trivy AWS-0098 (customer-managed key) suppressed, not fixed

Every secret container here trips AWS-0098 ("Secrets Manager should
use customer managed keys") -- deliberately left unfixed, decided
2026-09-14. LOW severity, and these are containers only (no
`aws_secretsmanager_secret_version` anywhere in this repo -- real
values are set out-of-band, Terraform never even handles plaintext).

What actually makes this different from every other trivy fix in this
workspace's security-audit rollout: Secrets Manager's KMS key has to be
usable directly by every principal that reads or writes a secret
*value*, not routed through a single AWS service principal the way
CloudWatch Logs/CloudTrail/SNS are. Tracing the real consumers turned
up 5 separate IAM identities across 4 repos that would all need new KMS
grants to keep working: `julian` (`[`terraform-state`](https://github.com/KandlerLi/terraform-state)/
operator.tf`, read/write on all 12), `dyndns`'s own Lambda role
(`dyndns/fritzbox`), `k3s-apps`'s CI role (8 of the `home-infra/*`
groups plus both `k3s-apps/*` ones), and `home_infra_local`/
`k3s_bootstrap_local` ([`terraform-state`](https://github.com/KandlerLi/terraform-state), `home-infra/
monitoring`+`nextcloud` and `home-infra/github-runner` respectively).
Missing even one of those grants means that principal silently loses
the ability to decrypt a secret it depends on. Not proportionate to
fix for a LOW-severity, metadata-only finding -- revisit only if the
real risk profile changes (e.g. these containers start holding
anything more sensitive than they do today).

## Rotation

Per-secret rotation procedures: `runbooks/`. Cross-cutting rotation categories
and automated-rotation feasibility:
[`home-infra-docs/docs/runbooks/rotate-secrets.md`](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/runbooks/rotate-secrets.md). Only
`blocky_postgres_password` gets automated rotation (a scheduled GitHub
Actions workflow that lives in [`k3s-apps`](https://github.com/KandlerLi/k3s-apps), since bootstrap repos have
no runner); everything else is manual-by-design.

`rotation-schedule.json` (this repo's own root) plus
`.github/workflows/check-secret-rotation.yml` close the private task list's
"Manually-rotated Secrets Manager secrets have no rotation reminder" --
a **reminder**, not automated rotation: a daily scheduled job emails
`julian.kandler@outlook.com` once a listed secret is within 7 days of
its recorded `last_rotated + rotate_every_days` deadline, via the
already-verified `alerts@jkandler.de` SES identity ([`ses-relay`](https://github.com/KandlerLi/ses-relay)).
Covers every real credential in this repo (tracked per-key, not
per-container, since a multi-key group like `home-infra/authelia`
holds several keys with unrelated rotation history) except
`blocky_postgres_password`, which already has real automated rotation
([`k3s-apps`](https://github.com/KandlerLi/k3s-apps)' `rotate-blocky-postgres.yml`) that this
manually-maintained file would never stay in sync with. Only
`k3s-apps/ghcr-pull-token` has a real platform-enforced deadline
(GitHub's own 90-day classic-PAT expiry -- see
[`home-infra-docs`](https://github.com/KandlerLi/home-infra-docs)' own `decisions.md` entry on why that
has to stay a classic PAT); every other entry's interval is a
self-imposed hygiene choice, not a hard deadline -- rotate the real
credential first, then update `last_rotated` in the same change; the
file only ever reflects what's already true, it never drives rotation
itself. Each entry carries its own `runbook_url` -- a direct link to
its own `runbooks/<group>.md`, not one shared file -- so the
reminder email points straight at the exact rotation procedure for
that credential. The `authelia-oidc:*` pairs link the client's
own README (e.g. Grafana/Nextcloud), which already documents
the coordinated two-secret procedure and cross-references the matching
half in `runbooks/home-infra/authelia.md`, so one link per entry
is still enough even though those pairs span two secret groups.

Credentials kept outside Secrets Manager (in `pass` or on paper) are
cataloged in [`runbooks/outside-secrets-manager.md`](../runbooks/outside-secrets-manager.md).
The scheduled ones are in the same file with the id prefix `pass:`,
next to `drill:offline-recovery` for the yearly offline restore drill.

`scripts/check-secret-rotation.sh` does the check and sends the mail. It
needs an AWS session with `ses:SendEmail` on the `jkandler.de` identity
and `jq` on PATH; the workflow provides both (its OIDC role, and an
`apt-get install` of exactly what this one job needs). It never rotates
anything itself.

`scripts/sync-rotation-to-vikunja.sh` mirrors the schedule into the
Vikunja project "Secret Rotation" (ADR 0039, trial): one task per entry,
titled with its id, due at 09:00 Berlin time on the deadline, with a
reminder 7 days before and the runbook link. `manage-rotation-schedule.sh`
runs it after every edit; it uses the laptop's Vikunja token from `pass`
(`vikunja/claude-laptop`), runs only on the laptop and never in CI. The
JSON stays the source: the sync overwrites those tasks' fields, marks the
task of a removed entry done, and a failed sync leaves the email as the
safety net. Whether the email can go is part of Vikunja's trial
evaluation (tracker #86).

`rotation-schedule.md` is a generated, human-readable rendering of
`rotation-schedule.json` for browsing on GitHub -- a Markdown table,
sorted soonest-to-expire first, since GitHub renders `.json` as
syntax-highlighted code (never Markdown) and plain GFM tables have no
built-in column sort to fall back on. Generated by
`scripts/manage-rotation-schedule.sh`, which also doubles as the
day-to-day tool for recording a real rotation: run it with no
arguments after actually rotating a credential (see its own
`runbook_url`/`runbooks/<group>.md` for the procedure) and it
lists every secret, asks which one you just rotated, sets its
`last_rotated` to today in `rotation-schedule.json`, and regenerates
`rotation-schedule.md` to match. Run with `--render-only` to
regenerate just the Markdown after hand-editing the JSON (e.g. adding
a new secret) without rotating anything.
