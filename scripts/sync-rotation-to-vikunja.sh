#!/usr/bin/env bash
# Usage: ./scripts/sync-rotation-to-vikunja.sh [--dry-run]; see README, "Rotation".
# Mirrors rotation-schedule.json into Vikunja's project "Secret Rotation": one
# task per entry, due at its deadline, reminder 7 days before. The JSON stays
# the source; the script owns these tasks and overwrites their fields.

set -euo pipefail

schedule_file="rotation-schedule.json"
api="https://tasks.jkandler.de/api/v1"
project_id=9
pass_entry="vikunja/claude-laptop"
reminder='[{"relative_to":"due_date","relative_period":-604800}]'

fail() {
  echo "sync-rotation-to-vikunja: $1" >&2
  exit 1
}

dry_run=false
if [ "${1:-}" = "--dry-run" ]; then
  dry_run=true
elif [ -n "${1:-}" ]; then
  fail "unknown argument '${1}' (only --dry-run is supported)"
fi

for cmd in curl jq claude-pass; do
  command -v "${cmd}" >/dev/null || fail "${cmd} not found"
done
[ -f "${schedule_file}" ] || fail "${schedule_file} not found (run from the repo root)"

token="$(claude-pass show "${pass_entry}" 2>/dev/null | head -n1)" || true
[ -n "${token}" ] || fail "no Vikunja token in claude-pass ${pass_entry}"

# Headers go through a file descriptor, so the token stays out of the process list.
vk() {
  curl -sS --fail-with-body \
    -H @<(printf 'Authorization: Bearer %s\nContent-Type: application/json\n' "${token}") "$@"
}

existing="$(vk "${api}/tasks?per_page=500&filter=project%20%3D%20${project_id}%20%26%26%20(done%20%3D%20false%20%7C%7C%20done%20%3D%20true)")" \
  || fail "could not list the project's tasks (token expired? Vikunja down?)"

# Desired state per entry: title, HTML description, Berlin 09:00 on the deadline.
desired="$(jq -c '.secrets[]' "${schedule_file}" | while read -r entry; do
  last_rotated="$(jq -r .last_rotated <<<"${entry}")"
  interval="$(jq -r .rotate_every_days <<<"${entry}")"
  due_day="$(date -u -d "${last_rotated} +${interval} days" +%F)"
  due="$(TZ=Europe/Berlin date -d "${due_day} 09:00" +%Y-%m-%dT%H:%M:%S%:z)"
  jq -c --arg due "${due}" --argjson reminders "${reminder}" '{
    title: .id,
    description: ("<p>" + (.description | @html) + "</p><p><a href=\"" + (.runbook_url | @html) + "\">Runbook</a></p>"),
    due_date: $due,
    reminders: $reminders,
    done: false
  }' <<<"${entry}"
done)"

created=0
updated=0
unchanged=0
while read -r want; do
  title="$(jq -r .title <<<"${want}")"
  have="$(jq -c --arg t "${title}" '[.[] | select(.title == $t)] | first // empty' <<<"${existing}")"
  if [ -z "${have}" ]; then
    echo "    create ${title}"
    ${dry_run} || vk -X PUT "${api}/projects/${project_id}/tasks" -d "${want}" >/dev/null
    created=$((created + 1))
    continue
  fi
  want_due="$(date -d "$(jq -r .due_date <<<"${want}")" +%s)"
  have_due="$(date -d "$(jq -r .due_date <<<"${have}")" +%s)"
  if [ "${want_due}" = "${have_due}" ] \
    && jq -e --argjson w "${want}" '.description == $w.description and .done == false
         and ([.reminders[]? | {relative_to, relative_period}] == $w.reminders)' <<<"${have}" >/dev/null; then
    unchanged=$((unchanged + 1))
    continue
  fi
  id="$(jq -r .id <<<"${have}")"
  echo "    update ${title} (due $(jq -r .due_date <<<"${want}" | cut -c1-10))"
  ${dry_run} || vk -X POST "${api}/tasks/${id}" -d "${want}" >/dev/null
  updated=$((updated + 1))
done <<<"${desired}"

# Entries dropped from the JSON: mark their tasks done (the token can't delete).
retired=0
for id in $(jq -r --argjson want "$(jq -s '[.[].title]' <<<"${desired}")" \
  '.[] | select(.done == false and ((.title as $t | $want | index($t)) | not)) | .id' <<<"${existing}"); do
  task="$(jq -c --argjson id "${id}" '.[] | select(.id == $id)' <<<"${existing}")"
  echo "    done   $(jq -r .title <<<"${task}") (no longer in ${schedule_file})"
  ${dry_run} || vk -X POST "${api}/tasks/${id}" \
    -d "$(jq -c '{title, description, due_date, done: true}' <<<"${task}")" >/dev/null
  retired=$((retired + 1))
done
unset token

prefix=""
${dry_run} && prefix="(dry run) "
echo "${prefix}Vikunja: ${created} created, ${updated} updated, ${unchanged} unchanged, ${retired} marked done"
