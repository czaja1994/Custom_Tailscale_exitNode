#!/usr/bin/env bash
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"

test_via6_prefix_site1() {
  assert_eq "fd7a:115c:a1e0:b1a:0:1:c0a8:100/120" "$(via6_prefix 1 192.168.1.0/24)" via6_prefix_site1
}
test_via6_addr_site1() {
  assert_eq "fd7a:115c:a1e0:b1a:0:1:c0a8:114" "$(via6_addr 1 192.168.1.20)" via6_addr_site1
}
test_via6_prefix_site10_is_hex() {
  assert_eq "fd7a:115c:a1e0:b1a:0:a:a00:0/104" "$(via6_prefix 10 10.0.0.0/8)" via6_prefix_site10
}
test_via6_prefix_site_max() {
  assert_eq "fd7a:115c:a1e0:b1a:0:ffff:c0a8:a00/120" "$(via6_prefix 65535 192.168.10.0/24)" via6_prefix_site_max
}
test_site_hex_max() {
  assert_eq "ffff" "$(site_hex 65535)" site_hex_max
}
test_valid_site_id_bounds() {
  assert_ok site_id_0 valid_site_id 0
  assert_ok site_id_65535 valid_site_id 65535
  assert_fail site_id_65536 valid_site_id 65536
  assert_fail site_id_text valid_site_id abc
}
test_cidr_network_normalises_host_bits() {
  assert_eq "192.168.10.0/24" "$(cidr_network 192.168.10.5/24)" cidr_network_host_bits
  assert_eq "10.0.0.0/8" "$(cidr_network 10.20.30.40/8)" cidr_network_slash8
}
test_valid_cidr() {
  assert_ok cidr_ok valid_cidr 192.168.1.0/24
  assert_fail cidr_mask33 valid_cidr 192.168.1.0/33
  assert_fail cidr_nomask valid_cidr 192.168.1.0
}
test_valid_ipv4() {
  assert_ok ipv4_ok valid_ipv4 192.168.1.20
  assert_fail ipv4_256 valid_ipv4 256.1.1.1
  assert_fail ipv4_short valid_ipv4 1.2.3
}
test_valid_authkey() {
  assert_ok authkey_ok valid_authkey tskey-auth-kAbc123-XYZ
  assert_fail authkey_space valid_authkey " tskey-auth-abc"
  assert_fail authkey_api valid_authkey tskey-api-x
}
test_build_routes_multiple_vlans() {
  assert_eq "192.168.10.0/24,192.168.20.0/24,fd7a:115c:a1e0:b1a:0:2:c0a8:a00/120,fd7a:115c:a1e0:b1a:0:2:c0a8:1400/120" \
    "$(build_routes 2 "192.168.10.5/24, 192.168.20.0/24" yes)" build_routes_vlans
}
test_build_routes_rejects_bad_cidr() {
  assert_fail build_routes_bad build_routes 1 "192.168.1.0/40" yes
}
