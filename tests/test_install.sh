#!/usr/bin/env bash

_dry_run_output() {
  local tmp
  tmp="$(mktemp -d)"
  ENV_FILE="$tmp/.env" "$BASH" "$ROOT/install.sh" --dry-run < "$ROOT/tests/fixtures/answers.txt" 2>&1
  rm -rf "$tmp"
}

test_install_dry_run_plan() {
  local out
  out="$(_dry_run_output)"
  assert_contains "$out" "+ pct create 120" install_pct_create
  assert_contains "$out" "tag=20" install_vlan_tag
  assert_contains "$out" "lxc.cgroup2.devices.allow: c 10:200 rwm" install_tun_cgroup
  assert_contains "$out" "lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file" install_tun_mount
  assert_contains "$out" "--advertise-routes=192.168.20.0/24,fd7a:115c:a1e0:b1a:0:1:c0a8:1400/120" install_routes
  assert_contains "$out" "open \"smb://nas.home/media\"" install_client_block
}

test_install_masks_authkey() {
  local out
  out="$(_dry_run_output)"
  assert_not_contains "$out" "tskey-auth-FIXTURE123" install_key_masked
  assert_contains "$out" "/root/.ts-authkey" install_key_via_file
}

test_install_rejects_bad_key_before_create() {
  local out tmp
  tmp="$(mktemp -d)"
  out="$(sed 's/^tskey-auth-FIXTURE123$/tskey-api-nope/' "$ROOT/tests/fixtures/answers.txt" \
    | ENV_FILE="$tmp/.env" "$BASH" "$ROOT/install.sh" --dry-run 2>&1)"
  rm -rf "$tmp"
  assert_not_contains "$out" "+ pct create" install_bad_key_no_create
}
