#!/usr/bin/env bash
# Shared helpers: messages, dry-run wrapper, validation and 4via6 math.
# Pure Bash, no external tools, safe to source.

VIA6_BASE="fd7a:115c:a1e0:b1a:0"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

# run CMD... : execute, or only print when DRY_RUN=1.
# Set RUN_MASK to a secret to hide it in the printed command.
run() {
  local shown="$*"
  [[ -n "${RUN_MASK:-}" ]] && shown="${shown//"$RUN_MASK"/tskey-auth-****}"
  printf '+ %s\n' "$shown"
  [[ "${DRY_RUN:-0}" == "1" ]] && return 0
  "$@"
}

valid_ipv4() {
  local ip="$1" o
  [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  for o in "${BASH_REMATCH[@]:1}"; do
    (( 10#$o <= 255 )) || return 1
  done
}

valid_cidr() {
  local cidr="$1"
  [[ "$cidr" == */* ]] || return 1
  local ip="${cidr%/*}" mask="${cidr#*/}"
  valid_ipv4 "$ip" || return 1
  [[ "$mask" =~ ^[0-9]{1,2}$ ]] && (( 10#$mask <= 32 ))
}

valid_authkey() { [[ "$1" =~ ^tskey-auth-[A-Za-z0-9-]+$ ]]; }

valid_site_id() { [[ "$1" =~ ^[0-9]{1,5}$ ]] && (( 10#$1 <= 65535 )); }

# ipv4 -> 32-bit integer
_ip2int() {
  local IFS=. a b c d
  read -r a b c d <<<"$1"
  echo $(( (10#$a << 24) | (10#$b << 16) | (10#$c << 8) | 10#$d ))
}

_int2ip() {
  local n="$1"
  echo "$(( (n >> 24) & 255 )).$(( (n >> 16) & 255 )).$(( (n >> 8) & 255 )).$(( n & 255 ))"
}

cidr_network() {
  valid_cidr "$1" || return 1
  local ip="${1%/*}" mask="${1#*/}" n m
  n=$(_ip2int "$ip")
  if (( mask == 0 )); then m=0; else m=$(( (0xFFFFFFFF << (32 - mask)) & 0xFFFFFFFF )); fi
  echo "$(_int2ip $(( n & m )))/$mask"
}

ipv4_hex() {
  valid_ipv4 "$1" || return 1
  local n
  n=$(_ip2int "$1")
  printf '%x:%x\n' $(( (n >> 16) & 0xFFFF )) $(( n & 0xFFFF ))
}

site_hex() {
  valid_site_id "$1" || return 1
  printf '%x\n' $(( 10#$1 ))
}

via6_addr() {
  local site="$1" ip="$2"
  echo "${VIA6_BASE}:$(site_hex "$site"):$(ipv4_hex "$ip")"
}

via6_prefix() {
  local site="$1" net
  net=$(cidr_network "$2") || return 1
  echo "$(via6_addr "$site" "${net%/*}")/$(( 96 + ${net#*/} ))"
}

# build_routes SITE "CIDR, CIDR" EXIT -> IPv4 routes then 4via6 routes, comma-joined.
# EXIT is accepted for symmetry with the installer; the exit node is a separate flag.
build_routes() {
  local site="$1" list="$2" c net
  local -a v4=() v6=()
  valid_site_id "$site" || return 1
  IFS=',' read -r -a items <<<"${list// /}"
  for c in "${items[@]}"; do
    [[ -z "$c" ]] && continue
    net=$(cidr_network "$c") || return 1
    v4+=("$net")
    v6+=("$(via6_prefix "$site" "$net")")
  done
  (( ${#v4[@]} > 0 )) || return 1
  local IFS=,
  echo "${v4[*]},${v6[*]}"
}
