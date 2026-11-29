#!/usr/bin/env bash
# Minimal test runner: sources tests/test_*.sh and runs every test_* function.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT
FAILS=0
PASSES=0

assert_eq() {
  local expected="$1" actual="$2" name="$3"
  if [[ "$expected" == "$actual" ]]; then
    PASSES=$((PASSES + 1))
  else
    FAILS=$((FAILS + 1))
    printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$name" "$expected" "$actual"
  fi
}

assert_ok() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then PASSES=$((PASSES + 1)); else FAILS=$((FAILS + 1)); printf 'FAIL %s (expected success)\n' "$name"; fi
}

assert_fail() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then FAILS=$((FAILS + 1)); printf 'FAIL %s (expected failure)\n' "$name"; else PASSES=$((PASSES + 1)); fi
}

assert_contains() {
  local haystack="$1" needle="$2" name="$3"
  if [[ "$haystack" == *"$needle"* ]]; then PASSES=$((PASSES + 1)); else FAILS=$((FAILS + 1)); printf 'FAIL %s\n  missing: %s\n' "$name" "$needle"; fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" name="$3"
  if [[ "$haystack" != *"$needle"* ]]; then PASSES=$((PASSES + 1)); else FAILS=$((FAILS + 1)); printf 'FAIL %s\n  must not contain: %s\n' "$name" "$needle"; fi
}

for f in "$ROOT"/tests/test_*.sh; do
  # shellcheck source=/dev/null
  source "$f"
done

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do
  "$t"
done

printf '%d passed, %d failed\n' "$PASSES" "$FAILS"
[[ "$FAILS" -eq 0 ]]
