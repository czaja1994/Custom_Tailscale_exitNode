#!/usr/bin/env bash
# Regression tests for the final review findings.

_load_install() {
  # Source install.sh without running main.
  # shellcheck source=install.sh
  INSTALL_NO_MAIN=1 source "$ROOT/install.sh"
}

test_setup_tailscale_returns_zero_on_real_run() {
  local rc
  rc=$( (
    _load_install
    set +e
    DRY_RUN=0; CTID=120; SITE_ID=1; SUBNETS=192.168.20.0/24; EXIT_NODE=yes
    TS_AUTHKEY=tskey-auth-X; CT_HOSTNAME=ts-gw
    # shellcheck disable=SC2329
    pct() { :; }
    setup_tailscale >/dev/null 2>&1
    echo $?
  ) )
  assert_eq "0" "$rc" fix_setup_tailscale_rc
}

test_rejected_key_not_echoed() {
  local out tmp
  tmp="$(mktemp -d)"
  out="$(sed 's/^tskey-auth-FIXTURE123$/tskey-api-nope/' "$ROOT/tests/fixtures/answers.txt" \
    | ENV_FILE="$tmp/.env" "$BASH" "$ROOT/install.sh" --dry-run 2>&1)"
  rm -rf "$tmp"
  assert_not_contains "$out" "tskey-api-nope" fix_rejected_key_hidden
}

test_key_not_on_command_line() {
  local out tmp
  tmp="$(mktemp -d)"
  out="$(ENV_FILE="$tmp/.env" "$BASH" "$ROOT/install.sh" --dry-run < "$ROOT/tests/fixtures/answers.txt" 2>&1)"
  rm -rf "$tmp"
  assert_not_contains "$out" "TS_AUTHKEY=" fix_no_key_in_env_args
  assert_contains "$out" "/root/.ts-authkey --perms 0600" fix_key_pushed_as_file
  assert_contains "$out" "Disable key expiry" fix_key_expiry_note
  assert_contains "$out" "tag:" fix_tag_approver_note
}

test_setup_in_ct_uses_key_file_and_scoped_sysctl() {
  local s
  s="$(cat "$ROOT/lib/setup-in-ct.sh")"
  assert_not_contains "$s" "sysctl -q --system" fix_no_sysctl_system
  assert_contains "$s" "sysctl -q -p /etc/sysctl.d/99-tailscale.conf" fix_sysctl_scoped
  # shellcheck disable=SC2016
  assert_contains "$s" '--auth-key="file:${TS_AUTHKEY_FILE}"' fix_authkey_file
}

test_check_tun_fails_without_device() {
  local rc
  rc=$( ( _load_install; set +e; TUN_DEV=/nonexistent/tun check_tun >/dev/null 2>&1; echo $? ) )
  assert_eq "1" "$rc" fix_check_tun_missing
}

test_setup_in_ct_always_removes_key_file() {
  local s
  s="$(cat "$ROOT/lib/setup-in-ct.sh")"
  # shellcheck disable=SC2016
  assert_contains "$s" "trap 'rm -f \"\${TS_AUTHKEY_FILE:-}\"' EXIT" fix_key_file_trap
  assert_contains "$s" "export LANG=C.UTF-8 LC_ALL=C.UTF-8" fix_locale
}

test_setup_failure_prints_retry_hint() {
  local out
  out=$( (
    _load_install
    set +e
    DRY_RUN=0; CTID=199; SITE_ID=1; SUBNETS=192.168.20.0/24; EXIT_NODE=yes
    TS_AUTHKEY=tskey-auth-X; CT_HOSTNAME=ts-gw
    # shellcheck disable=SC2329
    pct() { [[ "$1" == exec ]] && return 1; return 0; }
    setup_tailscale 2>&1
    echo "rc=$?"
  ) )
  assert_contains "$out" "pct destroy 199" fix_retry_hint
  assert_contains "$out" "rc=1" fix_setup_fail_rc
}
