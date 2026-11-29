#!/usr/bin/env bash
# Runs INSIDE the Debian 12 LXC. Installs and configures Tailscale as
# subnet router (+ optional exit node). Safe to re-run.
#
# Required env: TS_HOSTNAME TS_ROUTES TS_EXIT_NODE(yes|no)
# First login also needs TS_AUTHKEY_FILE (a 0600 file holding the auth key),
# or TS_AUTHKEY (written to a temporary 0600 file for you).
set -euo pipefail
export LANG=C.UTF-8 LC_ALL=C.UTF-8
# Never leave the auth key behind, even when something fails.
trap 'rm -f "${TS_AUTHKEY_FILE:-}"' EXIT

: "${TS_HOSTNAME:?TS_HOSTNAME is required}"
: "${TS_ROUTES:?TS_ROUTES is required}"
: "${TS_EXIT_NODE:=yes}"

log() { printf '[setup-in-ct] %s\n' "$*"; }

[[ -c /dev/net/tun ]] || { echo "ERROR: /dev/net/tun missing. Add the two lxc.* tun lines to the CT config and restart it." >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive

log "Installing base packages"
apt-get update -qq
apt-get install -y -qq curl gnupg ca-certificates ethtool >/dev/null

if ! command -v tailscale >/dev/null 2>&1; then
  log "Adding the official Tailscale apt repository"
  # shellcheck disable=SC1091
  . /etc/os-release
  codename="${VERSION_CODENAME:-bookworm}"
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/${codename}.noarmor.gpg" \
    -o /usr/share/keyrings/tailscale-archive-keyring.gpg
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/${codename}.tailscale-keyring.list" \
    -o /etc/apt/sources.list.d/tailscale.list
  apt-get update -qq
  apt-get install -y -qq tailscale >/dev/null
fi

log "Enabling IP forwarding"
cat > /etc/sysctl.d/99-tailscale.conf <<'CONF'
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
CONF
sysctl -q -p /etc/sysctl.d/99-tailscale.conf

log "Enabling UDP GRO forwarding on eth0 (better throughput)"
cat > /etc/systemd/system/tailscale-gro.service <<'UNIT'
[Unit]
Description=Enable UDP GRO forwarding for Tailscale
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/sbin/ethtool -K eth0 rx-udp-gro-forwarding on rx-gro-list off
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now tailscale-gro.service >/dev/null 2>&1 || log "GRO tweak not supported here (harmless)"
systemctl enable --now tailscaled >/dev/null

exit_flag="--advertise-exit-node=false"
[[ "$TS_EXIT_NODE" == "yes" ]] && exit_flag="--advertise-exit-node"

if tailscale status --json 2>/dev/null | grep -q '"BackendState": *"Running"'; then
  log "Already logged in; updating advertised routes"
  tailscale set --hostname="$TS_HOSTNAME" --advertise-routes="$TS_ROUTES" "$exit_flag"
else
  if [[ -z "${TS_AUTHKEY_FILE:-}" ]]; then
    : "${TS_AUTHKEY:?TS_AUTHKEY_FILE or TS_AUTHKEY is required for the first login}"
    TS_AUTHKEY_FILE="$(umask 077; mktemp)"
    printf '%s' "$TS_AUTHKEY" > "$TS_AUTHKEY_FILE"
  fi
  [[ -s "$TS_AUTHKEY_FILE" ]] || { echo "ERROR: auth key file $TS_AUTHKEY_FILE is empty or missing" >&2; exit 1; }
  log "Logging in to Tailscale"
  tailscale up --auth-key="file:${TS_AUTHKEY_FILE}" --hostname="$TS_HOSTNAME" \
    --advertise-routes="$TS_ROUTES" "$exit_flag"
fi

tailscale status
