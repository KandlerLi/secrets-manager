# Secret: `k3s-apps/claude-code`

**Terraform resource**:
`aws_secretsmanager_secret.this["k3s-apps/claude-code"]`, defined in the root
`main.tf` ([`secrets-manager`](https://github.com/KandlerLi/secrets-manager)). A new secret, not a migration
([ADR 0038](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/adr/0038-claude-code-jobs-and-remote-control-on-k3s.md),
Claude Code on k3s).

**Consumed by** (planned, not built yet): the External Secrets Operator in
the app's own namespace (its own `k3s-eso-<namespace>` role, ADR 0032),
through [`k3s-apps`](https://github.com/KandlerLi/k3s-apps). Each key goes into its own Kubernetes
Secret, so the Remote Control Deployment never receives the token.

The Remote Control workload's full account login is **not** here: it is
created inside the workload and listed in
[`outside-secrets-manager.md`](../outside-secrets-manager.md).

## Keys

### `claude_code_oauth_token`
Long-lived token from `claude setup-token`, read by the jobs CronJob as
`CLAUDE_CODE_OAUTH_TOKEN`. **Inference-only**: it runs `claude -p`
against Julian's subscription but cannot drive Remote Control or the
account. Valid for about a year.

**Set or rotate** on the laptop: run `claude setup-token`, then store the
printed token with the snippet below (silent prompt, never an argument).
Then force-sync the ExternalSecret so the next job run uses it. A token
that has leaked: log out of that session in the claude.ai account
settings, then rotate.

### `nextcloud_app_password`
App password of the dedicated non-admin Nextcloud account `claude-jobs`,
read only by the sync containers (`nextcloudcmd` over WebDAV against
`nextcloud-svc`). The `claude` containers never mount it.

**Set or rotate**: mint it with `occ` in the Nextcloud Pod, never
pre-provisioned (Nextcloud boundary), and store it in the same pipe, so
it is never displayed (zsh, with `aws login` done; first set 2026-12-02).
Then force-sync, and delete the old token (`occ user:auth-tokens:list
claude-jobs`, then `occ user:auth-tokens:delete claude-jobs <id>`) once
a sync has worked. `occ` prints a warning line first; the token is the
last line, 72 characters.

```zsh
V=$(kubectl -n apps exec deploy/nextcloud -c nextcloud -- php occ user:auth-tokens:add -n \
      --name "claude-jobs-$(date +%F)" -- claude-jobs | grep -E '^[A-Za-z0-9-]{20,}$' | tail -1)
[[ -n $V ]] && { aws secretsmanager get-secret-value --region eu-central-1 \
    --secret-id k3s-apps/claude-code --query SecretString --output text 2>/dev/null || echo '{}'; } \
  | V="$V" jq -c '. + {nextcloud_app_password: env.V}' \
  | aws secretsmanager put-secret-value --region eu-central-1 \
    --secret-id k3s-apps/claude-code --secret-string file:///dev/stdin >/dev/null
unset V
```

The account itself was created once with a login password generated
inside the Pod and discarded:
`kubectl -n apps exec deploy/nextcloud -c nextcloud -- sh -c 'OC_PASS=$(head -c 48 /dev/urandom | base64 | tr -d "\n") php occ user:add --password-from-env --display-name "Claude jobs" claude-jobs'`.

### `vikunja_token_remote`, `vikunja_token_jobs`, `vikunja_token_tasks`

Vikunja API tokens for Claude Code's tasks access (ADR 0038, Vikunja
amendment), one per workload. Their scopes are in k3s-apps'
`scripts/vikunja-api-tokens.json`; **never a delete scope**.

**Set or rotate** before the 90-day expiry, from a k3s-apps checkout with
`aws login` done: `scripts/rotate-vikunja-api-token.sh remote jobs tasks`. It
asks for the session token of Julian's Vikunja browser login (Vikunja's
token endpoints refuse API tokens), creates each token, checks it, stores
it without showing it, force-syncs `claude-code-vikunja` (Reloader
restarts the Remote Control Pod; `tasks` goes to `claude-code-tasks`) and
deletes the old token. Then check
that Claude still lists tasks.

### `immo_app_password`, `immo_criteria`, `immo_recipient`

The property search job (ADR 0038, property search amendment; k3s-apps'
`argocd/claude-code/README.md`), all three in the ExternalSecret
`claude-code-immo`.

- `immo_app_password`: app password of the Stalwart account `immo`
  (`immo@jkandler.de`), mounted only in the `fetch` and `send` containers.
  **Set or rotate**: create it in Stalwart's `/account` as `immo` (needs the
  brief switch to the internal directory, Stalwart runbook), store it with the
  snippet below, force-sync, delete the old one after a run has worked.
- `immo_criteria`: the search criteria as free text, mounted only in the
  `claude` container. Private, so not in the public k3s-apps repo. Change it
  whenever the search changes (snippet for a file below); not rotated.
- `immo_recipient`: the address the digest goes to. Not rotated.

A multi-line value such as the criteria, from a file you wrote:

```zsh
F=~/immo-criteria.txt
{ aws secretsmanager get-secret-value --region eu-central-1 \
    --secret-id k3s-apps/claude-code --query SecretString --output text 2>/dev/null || echo '{}'; } \
  | jq --rawfile v "$F" '. + {immo_criteria: $v}' \
  | aws secretsmanager put-secret-value --region eu-central-1 \
    --secret-id k3s-apps/claude-code --secret-string file:///dev/stdin >/dev/null
```

Force-sync after a change:
`kubectl -n claude-code annotate externalsecret claude-code-immo force-sync=$(date +%s) --overwrite`.

### `tasks_app_password`, `tasks_recipient`

The task digest job (ADR 0038, task digest amendment; k3s-apps'
`argocd/claude-code/README.md`), both in the ExternalSecret
`claude-code-tasks`, together with `vikunja_token_tasks` above.

- `tasks_app_password`: app password of the Stalwart account `tasks`
  (`tasks@jkandler.de`), used only to submit the digest on 465.
- `tasks_recipient`: the address the digest goes to. Not rotated.

**Create the account** (once) with the Stalwart admin API key through the
management API, no switch to the internal directory. `b` is the domain id of
`jkandler.de`; the answer names the new account's id. Created 2026-12-08
as id `f`.

```zsh
kubectl -n apps port-forward svc/stalwart-internal 18083:8080 >/dev/null 2>&1 & PF=$!; sleep 3
K=$(pass show mail/admin/api | head -1)
curl -sS -X POST http://127.0.0.1:18083/jmap/ \
  -H @<(printf 'Authorization: Bearer %s\nContent-Type: application/json\n' "$K") \
  -d '{"using":["urn:ietf:params:jmap:core","urn:stalwart:jmap"],"methodCalls":[
    ["x:Account/set",{"create":{"tasks":{"@type":"User","name":"tasks","domainId":"b",
      "description":"Sender of the claude-code task digest (ADR 0038)",
      "roles":{"@type":"User"},"permissions":{"@type":"Inherit"},"quotas":{},"aliases":{},
      "credentials":{},"memberGroupIds":{},"encryptionAtRest":{"@type":"Disabled"}}}},"c"],
    ["x:Account/get",{"ids":null,"properties":["id","name","emailAddress"]},"g"]]}' | jq .
unset K; kill $PF
```

**Set or rotate the app password**: with `aws login` done, the block below
destroys the old app password (leave `OLD` empty the first time) and
creates a new one. Stalwart returns the secret once; it goes straight into
this group and is never shown. `x:AppPassword/get` with the account id lists
the existing ids. Then force-sync and run the job once
(`kubectl -n claude-code create job tasks-test --from=cronjob/claude-code-tasks`).

```zsh
ACC=f; OLD=   # app password in use since 2026-12-08: b
if aws sts get-caller-identity >/dev/null 2>&1; then
  D=$([[ -n $OLD ]] && printf '["x:AppPassword/set",{"accountId":"%s","destroy":["%s"]},"x"],' "$ACC" "$OLD")
  kubectl -n apps port-forward svc/stalwart-internal 18083:8080 >/dev/null 2>&1 & PF=$!; sleep 3
  K=$(pass show mail/admin/api | head -1)
  R=$(curl -sS -X POST http://127.0.0.1:18083/jmap/ \
    -H @<(printf 'Authorization: Bearer %s\nContent-Type: application/json\n' "$K") \
    -d '{"using":["urn:ietf:params:jmap:core","urn:stalwart:jmap"],"methodCalls":['"$D"'
      ["x:AppPassword/set",{"accountId":"'"$ACC"'","create":{"p":{"description":"claude-code-tasks","permissions":{"@type":"Inherit"},"allowedIps":{}}}},"c"]]}')
  unset K; kill $PF
  S=$(printf '%s' "$R" | jq -r '[.. | objects | .secret? // empty | strings] | first // empty')
  printf '%s' "$R" | jq 'walk(if type == "object" then del(.secret) else . end)'
  if [[ -n $S ]]; then
    aws secretsmanager get-secret-value --region eu-central-1 \
        --secret-id k3s-apps/claude-code --query SecretString --output text \
      | S="$S" jq -c '. + {tasks_app_password: env.S}' \
      | aws secretsmanager put-secret-value --region eu-central-1 \
        --secret-id k3s-apps/claude-code --secret-string file:///dev/stdin >/dev/null && echo stored
  fi
  unset R S D
else
  echo "aws session expired, nothing created"
fi
```

`tasks_recipient` is stored with the snippet under "Storing a value".
Force-sync after a change:
`kubectl -n claude-code annotate externalsecret claude-code-tasks force-sync=$(date +%s) --overwrite`.

## Storing a value

Merges one key into the group's JSON without printing the group or
putting the value on a command line. `K` is the key name from above.

```zsh
K=claude_code_oauth_token   # or nextcloud_app_password
umask 077; T=$(mktemp)
read -rs "V?Value for $K (not shown): "; echo
{ aws secretsmanager get-secret-value --region eu-central-1 \
    --secret-id k3s-apps/claude-code --query SecretString --output text 2>/dev/null \
  || echo '{}'; } \
  | V="$V" jq --arg k "$K" '. + {($k): env.V}' > "$T"
aws secretsmanager put-secret-value --region eu-central-1 \
  --secret-id k3s-apps/claude-code --secret-string "file://$T" >/dev/null
rm -f "$T"; unset V
```

Check without printing values:
`aws secretsmanager get-secret-value --region eu-central-1 --secret-id k3s-apps/claude-code --query SecretString --output text | jq 'keys'`.

After rotating, update `last_rotated` for the key in
[`rotation-schedule.json`](../../rotation-schedule.json).

## Automated rotation

Not automated. `claude setup-token` needs an interactive browser login,
and the app password needs `occ` in the Nextcloud Pod.
