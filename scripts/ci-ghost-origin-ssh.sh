#!/usr/bin/env bash
# Send Ghost Admin/API traffic from GitHub Actions to the VPS origin over SSH.
# Public blog.themarfa.name stays on Cloudflare Bot Fight Mode.
set -euo pipefail

: "${VPS_HOST:?Need secret VPS_HOST}"
: "${VPS_USER:?Need secret VPS_USER}"
: "${VPS_SSH_KEY:?Need secret VPS_SSH_KEY}"

GHOST_PUBLIC_HOST="${GHOST_PUBLIC_HOST:-blog.themarfa.name}"
KEY_FILE="${HOME}/.ssh/ghost_vps"

install -d -m 700 "${HOME}/.ssh"
printf '%s\n' "${VPS_SSH_KEY}" > "${KEY_FILE}"
chmod 600 "${KEY_FILE}"
ssh-keyscan -T 15 -H "${VPS_HOST}" >> "${HOME}/.ssh/known_hosts"

# Bind local 443 so https://blog.themarfa.name keeps a matching origin certificate.
sudo ssh -i "${KEY_FILE}" -o IdentitiesOnly=yes -o ExitOnForwardFailure=yes \
  -f -N -L "443:127.0.0.1:443" "${VPS_USER}@${VPS_HOST}"
sleep 1

if ! grep -qE "[[:space:]]${GHOST_PUBLIC_HOST}([[:space:]]|$)" /etc/hosts; then
  echo "127.0.0.1 ${GHOST_PUBLIC_HOST}" | sudo tee -a /etc/hosts >/dev/null
fi

body="$(curl -fsS --max-time 30 "https://${GHOST_PUBLIC_HOST}/ghost/api/admin/site/")"
printf '%s' "${body}" | grep -q '"site"'
echo "Ghost origin SSH tunnel ready for ${GHOST_PUBLIC_HOST}"
