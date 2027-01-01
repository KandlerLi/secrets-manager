terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# julian's read/write grant on these lives in terraform-state's operator.tf, not here.
locals {
  secrets = {
    "dyndns/fritzbox" = "HTTP Basic credentials used by the FRITZ!Box DynDNS client"

    "fritzbox/terraform" = "The dedicated FRITZ!Box user KandlerLi/fritzbox's Terraform authenticates to TR-064 as"

    "home-infra/argocd"           = "The Argo CD instances' Authelia OIDC client secrets, plaintext halves of the pairs (KandlerLi/k3s-bootstrap's argocd.tf, argocd_platform.tf)"
    "home-infra/authelia"         = "Authelia's own session/storage/OIDC secrets (KandlerLi/k3s-apps' modules/authelia)"
    "home-infra/blocky"           = "Blocky's own Postgres query-log password (also read by Grafana's datasource config)"
    "home-infra/grafana"          = "Grafana's own Authelia OIDC client secret (plaintext half of the pair)"
    "home-infra/ingress"          = "The ACME DNS-01 Route53 IAM keypair (dyndns's own traefik-acme-dns01 user)"
    "home-infra/monitoring"       = "Alertmanager/Authelia's shared SES SMTP identity and the ntfy topic"
    "home-infra/nextcloud"        = "Nextcloud's own Authelia OIDC client secret (plaintext half of the pair; Nextcloud on k3s, ADR 0033)"
    "home-infra/nextcloud-backup" = "Password of the homeserver's restic repository for Nextcloud's files (ADR 0033; consumed by KandlerLi/home-infra's Ansible only)"

    "k3s-apps/bulwark"     = "Bulwark webmail's own Authelia OIDC client secret (plaintext half of the pair)"
    "k3s-apps/claude-code" = "Claude Code's setup-token (inference-only), the claude-jobs Nextcloud app password, its Vikunja API tokens and the property search job's mailbox password, criteria and recipient (ADR 0038)"
    "k3s-apps/eurooffice"  = "JWT and secure-link secrets of Euro-Office on k3s (ADR 0034)"
    "k3s-apps/nextcloud"   = "Nextcloud-on-k3s' own PostgreSQL password and initial admin password (ADR 0033)"
    "k3s-apps/paperless"   = "Paperless-ngx's own Authelia OIDC client secret (plaintext half of the pair)"
    "k3s-apps/stalwart"    = "Stalwart management-API token (admin API key) used by KandlerLi/k3s-apps' Terraform provider"
    "k3s-apps/vaultwarden" = "Vaultwarden's own Authelia OIDC client secret (plaintext half of the pair)"
    "k3s-apps/vikunja"     = "Vikunja's own Authelia OIDC client secret (plaintext half of the pair) and its signing secret (ADR 0039)"

    "renovate/github-app" = "GitHub App credentials KandlerLi/renovate's scheduled workflow opens dependency update PRs with"
  }
}

# Containers only, values are set out-of-band. AWS-0098 suppressed: see README.
#trivy:ignore:AVD-AWS-0098
resource "aws_secretsmanager_secret" "this" {
  for_each = local.secrets

  name                    = each.key
  description             = each.value
  recovery_window_in_days = 7

  lifecycle {
    prevent_destroy = true
  }
}

# Groups moved to Parameter Store, one parameter per value: see README, "Parameter Store".
locals {
  parameters = {
    "/k3s-apps/bulwark/oidc-client-secret" = "Bulwark webmail's Authelia OIDC client secret (plaintext half of the pair)"
    "/k3s-apps/bulwark/session-secret"     = "Signs Bulwark webmail's session cookies"
  }
}

resource "aws_ssm_parameter" "this" {
  for_each = local.parameters

  name             = each.key
  description      = each.value
  type             = "SecureString"
  value_wo         = "placeholder"
  value_wo_version = 1

  lifecycle {
    prevent_destroy = true
    # Without this, a changed description would overwrite the live value.
    ignore_changes = all
  }
}

# State-address remaps from past refactors: see README, "Collapsing the per-secret modules".
moved {
  from = module.k3s_apps_bulwark.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["k3s-apps/bulwark"]
}
moved {
  from = module.k3s_apps_stalwart.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["k3s-apps/stalwart"]
}
moved {
  from = module.home_infra_grafana.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["home-infra/grafana"]
}
moved {
  from = module.home_infra_ingress.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["home-infra/ingress"]
}
moved {
  from = module.home_infra_monitoring.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["home-infra/monitoring"]
}
moved {
  from = module.home_infra_nextcloud.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["home-infra/nextcloud"]
}
moved {
  from = module.dyndns_fritzbox.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["dyndns/fritzbox"]
}
moved {
  from = module.home_infra_blocky.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["home-infra/blocky"]
}
moved {
  from = module.home_infra_authelia.aws_secretsmanager_secret.this
  to   = aws_secretsmanager_secret.this["home-infra/authelia"]
}
