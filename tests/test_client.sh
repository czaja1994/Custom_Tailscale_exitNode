#!/usr/bin/env bash
# shellcheck source=lib/client.sh
source "$ROOT/lib/client.sh"

test_render_client_commands() {
  local out
  out="$(render_client nas.home 192.168.10.6 2 "My Share")"
  assert_contains "$out" 'echo "fd7a:115c:a1e0:b1a:0:2:c0a8:a06 nas.home" | sudo tee -a /etc/hosts' client_hosts_via6
  assert_contains "$out" 'echo "192.168.10.6 nas.home" | sudo tee -a /etc/hosts' client_hosts_v4
  assert_contains "$out" 'sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder' client_mac_flush
  assert_contains "$out" 'open "smb://nas.home/My%20Share"' client_mac_open
  # shellcheck disable=SC2016
  assert_contains "$out" 'sudo mount -t cifs "//nas.home/My Share" "/mnt/My Share" -o username=YOUR_USER,uid=$(id -u),gid=$(id -g)' client_linux_mount
  assert_contains "$out" 'sudo tailscale set --accept-routes' client_accept_routes
}

test_urlencode() {
  assert_eq "My%20Share" "$(urlencode "My Share")" urlencode_space
  assert_eq "a%26b" "$(urlencode "a&b")" urlencode_amp
  assert_eq "media" "$(urlencode media)" urlencode_plain
}
