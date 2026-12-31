# Credentials outside Secrets Manager

Most credentials here live in AWS Secrets Manager. A few can't: they are
what reaches AWS in the first place, unlock the operator's own machines,
or belong to a human login. This file catalogs them by name and kind
only, never by value or location.

## Storage classes

- **`pass`**: the operator's GPG-encrypted password store, mirrored to
  LUKS-encrypted offline media. Entry names below are `pass` paths.
- **`claude-pass`**: a separate password store on the laptop for Claude
  Code's own tokens only, encrypted to a passphrase-less key of its own
  (`~/.gnupg-claude`), so Claude Code unlocks it without the operator's
  passphrase. Encryption here guards only copies of the store without
  that key; the tokens in it are narrowly scoped, and Claude Code can use
  them anyway. Backed up with `pass`. Entry names are `claude-pass` paths.
- **Memory + paper**: needed to reach `pass` itself (or to open the
  offline media), so it can't depend on `pass`. Kept in memory and on
  paper only, except the offline media's passphrase, which also has a
  convenience copy in `pass`
  ([ADR 0030](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/adr/0030-credentials-outside-secrets-manager.md), amendment).
- **Workload volume**: created inside a workload, by an interactive login
  or by a vendor's service, and never handled as a value by a person, so there is nothing to put
  into Secrets Manager or `pass`. Revoked at the provider, or renewed as
  the catalog says ([ADR 0038](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/adr/0038-claude-code-jobs-and-remote-control-on-k3s.md)).

## Rotation triggers

- **Scheduled**: only where a stolen credential stays silently usable
  (API keys, app passwords). These have entries in
  [`rotation-schedule.json`](../rotation-schedule.json), id prefix
  `pass:`.
- **On suspicion**: rotate on suspected exposure, a lost or replaced
  device, or a change of who has access. Memorised passphrases are not
  rotated on a calendar; forced changes make them weaker, not stronger.

## Catalog

| Name | Kind | Storage | Trigger | Procedure |
|---|---|---|---|---|
| `aws/home-infra-local/*` | IAM access key pair, scripted identity | `pass` | Scheduled, 90 days | [Rotating `home-infra-local`](https://github.com/KandlerLi/terraform-state/blob/main/docs/README.md#rotating-home-infra-local) |
| `aws/k3s-bootstrap-local/*` | IAM access key pair, scripted identity | `pass` | Scheduled, 90 days | [Rotating `k3s-bootstrap-local`](https://github.com/KandlerLi/terraform-state/blob/main/docs/README.md#rotating-k3s-bootstrap-local) |
| `aws/repo-infra-local/*` | IAM access key pair, scripted identity | `pass` | Scheduled, 90 days | [Rotating `repo-infra-local`](https://github.com/KandlerLi/terraform-state/blob/main/docs/README.md#rotating-repo-infra-local) |
| `aws/AWS_ACCOUNT_ID` | Identifier, not a credential | `pass` | None | -- |
| `mail/admin/api` | Stalwart API key (`emergency`), full admin | `pass` | Scheduled, 180 days | [Stalwart API keys](#stalwart-emergency-api-key) |
| `mail/admin/*` (other) | Stalwart admin account login | `pass` | On suspicion | Stalwart admin UI or API |
| `mail/julian/app` | Mail client app password | `pass` | Scheduled, 365 days | Mint a new app password in Stalwart, update the client, revoke the old one |
| `docs/api` | Paperless API token | `pass` | On suspicion | Paperless profile page, regenerate token |
| `github/recovery-codes` | Account recovery codes | `pass` | After use, or on suspicion | Regenerate in GitHub settings |
| `npm/recovery-codes` | npm account recovery codes (the account owns the `@dockpost` scope; sign-in is a passkey in the password manager) | `pass` | After use, or on suspicion | Regenerate in the npm account settings |
| `dockpost/updater.key` | Dockpost's updater signing key (minisign, no passphrase); installed copies trust only its public key | `pass`, plus a `0600` file on the laptop and the `TAURI_SIGNING_PRIVATE_KEY` Actions secret of `dockpost/dockpost` | On suspicion | "A lost or leaked key" in `dockpost/dockpost`'s `docs/updates.md` |
| `dockpost/author.key` | Signing key of the first-party Dockpost add-ons (`org.dockpost.*`) in the add-on registry (no passphrase) | `pass`, plus a `0600` file on the laptop | On suspicion | "For maintainers" in `dockpost/dockpost`'s `registry/README.md` (new key by pull request; a stolen one goes into `revokedKeys`) |
| `ssh/id_ed25519` | SSH private key passphrase | `pass` | On suspicion | `ssh-keygen -p` |
| `hosts/*/sudo` | Host sudo password | `pass` | On suspicion | `passwd` on the host |
| `network/fritzbox/admin` | Router admin login | `pass` | On suspicion | FRITZ!Box UI |
| Laptop disk encryption | LUKS passphrase | Memory + paper | On suspicion | `cryptsetup luksAddKey`, test a boot, then `luksKillSlot` the old slot |
| Laptop login | Account password | Memory + paper | On suspicion | `passwd` |
| GPG key | Key passphrase | Memory + paper | On suspicion | `gpg --change-passphrase`, then refresh the offline media |
| Offline backup media | LUKS passphrase | Memory + paper, plus a copy in `pass` (`hosts/usb-sticks/luks`) | On suspicion | `cryptsetup luksChangeKey` on each medium, update the paper copies and the `pass` entry, then refresh the media |
| Password manager | Master password | Memory + paper | On suspicion | In the password manager |
| Laptop restic repository | restic repository password (backup of `pass`, GPG and SSH, so it can't depend on them) | Paper, plus a `0400` file on the laptop for the unattended timer | On suspicion | `laptop-restic key add`, update the file and the paper copies, then `laptop-restic key remove <old id>` (dotfiles README, Backup) |
| `vikunja/claude-laptop` | Vikunja API token for Claude Code on the laptop (ADR 0038) and the rotation sync (`scripts/sync-rotation-to-vikunja.sh`), no delete scope | `claude-pass` | Scheduled, 90 days | k3s-apps' `scripts/rotate-vikunja-api-token.sh laptop` (replaces the `claude-pass` entry and the old token), then `/mcp` reconnect in Claude Code |
| `vikunja/pass-sticks` | Vikunja API token of `pass-sticks` (dotfiles README, Offline sticks): keeps the "Refresh the offline backup media" task current, tasks only, no delete | `0400` file on the laptop | Scheduled, 90 days | k3s-apps' `scripts/rotate-vikunja-api-token.sh sticks` (replaces the file and the old token) |
| `tickbook/claude-laptop` | tickbook API token for Claude Code on the laptop (ADR 0040), per-user scopes, no delete or settings tools | `claude-pass` | Scheduled, 90 days | Regenerate in tickbook's settings with a 90-day expiry, `claude-pass insert -f tickbook/claude-laptop`, then `/mcp` reconnect in Claude Code |
| Claude Code Remote Control login | Full Claude account login (`claude auth login`), not inference-only | Workload volume: the Remote Control Deployment's PVC | Scheduled, 28 days (`pvc:claude-code-remote-login`), on suspicion | Log out the session in the claude.ai account settings or delete the PVC; log in again with `kubectl exec -it` ([k3s-apps' `argocd/claude-code/README.md`](https://github.com/KandlerLi/k3s-apps/blob/main/argocd/claude-code/README.md)) |
| Robot vacuum command key | Key the vendor cloud issues when the robot registers; encrypts commands to this one robot | Workload volume: `robot-proxy`'s PVC, a `0600` file ([ADR 0043](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/adr/0043-robot-vacuum-proxy-on-k3s.md)) | On suspicion | Restart the robot: it registers again and `robot-proxy` stores the new key |

## Offline recovery drill

Once a year (`drill:offline-recovery` in the schedule): restore GPG,
`pass` and `~/.ssh` from one offline medium on a machine other than the
operator laptop, decrypt one `pass` entry, and check the paper copies
are still readable. The restore steps are on the medium itself.

## Stalwart emergency API key

Stalwart holds exactly two API keys: `emergency` (`mail/admin/api`) and
`terraform` ([`k3s-apps/stalwart`](k3s-apps/stalwart.md)). To rotate
`emergency`: mint a new key with `x:ApiKey/set` (`create`), authenticated
with the current one; store it with `pass insert -f mail/admin/api`;
check it with `x:ApiKey/get`; then destroy the old key's id with the new
key. API details:
[`stalwart-mail-server.md`](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/runbooks/stalwart-mail-server.md).
