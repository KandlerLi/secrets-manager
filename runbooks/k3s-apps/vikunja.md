# Secret: `k3s-apps/vikunja`

**Terraform resource**:
`aws_secretsmanager_secret.this["k3s-apps/vikunja"]`, defined in the root
`main.tf`. A new secret, not a migration
([ADR 0039](https://github.com/KandlerLi/home-infra-docs/blob/main/docs/adr/0039-vikunja-task-list.md)).

**Consumed by**: the External Secrets Operator in `apps` (role
`k3s-eso-apps`, ADR 0032) through [`k3s-apps`](https://github.com/KandlerLi/k3s-apps)'
`argocd/vikunja/externalsecret.yaml`.

## Keys

### `authelia_oidc_vikunja_client_secret`

Plaintext half of the OIDC pair; the hash is
`authelia_oidc_vikunja_client_secret_hash` in
[`home-infra/authelia`](../home-infra/authelia.md). Set and rotate both
together with `k3s-apps`' `scripts/rotate-oidc-client-secret.sh vikunja`
(`--new` the first time).

### `service_secret`

Signs Vikunja's sessions. Rotating it signs every client out.

**Set or rotate**, random and never displayed (zsh, `aws login` done):

```zsh
{ aws secretsmanager get-secret-value --region eu-central-1 --secret-id k3s-apps/vikunja \
    --query SecretString --output text 2>/dev/null || echo '{}'; } \
  | V="$(openssl rand -hex 32)" jq -c '. + {service_secret: env.V}' \
  | aws secretsmanager put-secret-value --region eu-central-1 --secret-id k3s-apps/vikunja \
      --secret-string file:///dev/stdin >/dev/null
```

Then force-sync the ExternalSecret; Reloader restarts the Pod.

## Automated rotation

Not automated: the pair needs both halves at once, and the signing secret
ends every session.
