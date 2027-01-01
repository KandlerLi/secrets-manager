#!/usr/bin/env bash
# Usage: copy-to-parameter-store.sh <secret-id> <key> <parameter>; see README, "Moving a group to Parameter Store".
# Copies one value without printing it, then compares both copies. The parameter must exist already.

set -euo pipefail

region="eu-central-1"

fail() {
  echo "copy-to-parameter-store: $1" >&2
  exit 1
}

[ $# -eq 3 ] || fail "usage: $(basename "$0") <secret-id> <key> <parameter>"
secret_id="$1"
key="$2"
parameter="$3"
command -v jq >/dev/null || fail "jq not found"

live_value() {
  aws ssm get-parameter --region "${region}" --name "${parameter}" --with-decryption \
    --query Parameter.Value --output text
}

live_value >/dev/null || fail "${parameter} can't be read -- create it with terraform apply first"

value="$(aws secretsmanager get-secret-value --region "${region}" --secret-id "${secret_id}" \
  --query SecretString --output text | jq -er --arg k "${key}" '.[$k] | strings | select(endswith("\n") | not)')" \
  || fail "${secret_id} has no string value \"${key}\", or it ends in a newline, which this script would drop"
[ -n "${value}" ] || fail "${secret_id}'s \"${key}\" is empty"

# Through stdin, so the value never shows up in the process list.
printf '%s' "${value}" | aws ssm put-parameter --region "${region}" --name "${parameter}" \
  --type SecureString --overwrite --value file:///dev/stdin >/dev/null \
  || fail "put-parameter for ${parameter} failed"

[ "$(live_value)" = "${value}" ] || fail "${parameter} differs from ${secret_id}'s \"${key}\" after the copy"
echo "copied ${secret_id} ${key} -> ${parameter}, both copies match"
