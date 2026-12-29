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
# OpenSSH rejects keys with CR; GitHub secrets may keep Windows line endings.
umask 077
printf '%s\n' "${VPS_SSH_KEY}" | tr -d '\r' > "${KEY_FILE}"
chmod 600 "${KEY_FILE}"
KNOWN_HOSTS="${HOME}/.ssh/known_hosts"
ssh-keyscan -T 15 -H "${VPS_HOST}" >> "${KNOWN_HOSTS}"
if ! grep -q . "${KNOWN_HOSTS}"; then
  echo "ssh-keyscan wrote no host keys for VPS_HOST" >&2
  exit 1
fi

# Bind local 443 so https://blog.themarfa.name keeps a matching origin certificate.
# sudo ssh reads root's known_hosts unless UserKnownHostsFile is set.
sudo ssh -i "${KEY_FILE}" -o IdentitiesOnly=yes -o ExitOnForwardFailure=yes \
  -o UserKnownHostsFile="${KNOWN_HOSTS}" -o StrictHostKeyChecking=yes \
  -f -N -L "443:127.0.0.1:443" "${VPS_USER}@${VPS_HOST}"
sleep 1

if ! grep -qE "[[:space:]]${GHOST_PUBLIC_HOST}([[:space:]]|$)" /etc/hosts; then
  echo "127.0.0.1 ${GHOST_PUBLIC_HOST}" | sudo tee -a /etc/hosts >/dev/null
fi

body="$(curl -fsS --max-time 30 "https://${GHOST_PUBLIC_HOST}/ghost/api/admin/site/")"
printf '%s' "${body}" | grep -q '"site"'
echo "Ghost origin SSH tunnel ready for ${GHOST_PUBLIC_HOST}"
