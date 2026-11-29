#!/usr/bin/env bash
# Renders copy-paste commands for macOS and Linux clients.
# shellcheck source=lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

urlencode() {
  local s="$1" out="" c i
  for (( i = 0; i < ${#s}; i++ )); do
    c="${s:i:1}"
    case "$c" in
      [a-zA-Z0-9._~-]) out+="$c" ;;
      *) out+=$(printf '%%%02X' "'$c") ;;
    esac
  done
  echo "$out"
}

# render_client NAS_NAME NAS_IP SITE SHARE
render_client() {
  local name="$1" ip="$2" site="$3" share="$4" v6 enc
  v6=$(via6_addr "$site" "$ip") || return 1
  enc=$(urlencode "$share")
  # Literal $(id -u) must reach the user unexpanded.
  # shellcheck disable=SC2016
  local idopts='uid=$(id -u),gid=$(id -g)'
  cat <<OUT

================ CLIENT SETUP ================
Every client must accept subnet routes once:
  Linux:  sudo tailscale set --accept-routes
  macOS:  Tailscale menu > Settings > enable "Use Tailscale subnets"

Pick ONE hosts line per client:
  * 4via6 (recommended away from home: works even when the remote
    network uses the same subnet as yours; needs Tailscale connected)
  * IPv4  (simplest; also works at home with Tailscale off)
Do not add both for the same name.

---------------- macOS ----------------
# 4via6:
echo "${v6} ${name}" | sudo tee -a /etc/hosts
# or IPv4:
echo "${ip} ${name}" | sudo tee -a /etc/hosts
# then flush the DNS cache:
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
# mount the share (Finder):
open "smb://${name}/${enc}"

---------------- Linux ----------------
# 4via6:
echo "${v6} ${name}" | sudo tee -a /etc/hosts
# or IPv4:
echo "${ip} ${name}" | sudo tee -a /etc/hosts
# mount the share (needs cifs-utils):
sudo mkdir -p "/mnt/${share}"
sudo mount -t cifs "//${name}/${share}" "/mnt/${share}" -o username=YOUR_USER,${idopts}
# permanent mount: put credentials in /etc/samba/creds-${name} (chmod 600):
#   username=YOUR_USER
#   password=YOUR_PASSWORD
# and add to /etc/fstab (spaces in the share name must be written as \\040):
#   //${name}/${share// /\\040} /mnt/${share// /\\040} cifs credentials=/etc/samba/creds-${name},uid=1000,gid=1000,_netdev,x-systemd.automount 0 0
==============================================
OUT
}
