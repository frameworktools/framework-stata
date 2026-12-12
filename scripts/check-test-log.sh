#!/bin/sh
# Stata batch mode can return zero after a do-file error.
set -eu
log=$1
test -s "$log" || { echo "Missing or empty Stata log: $log" >&2; exit 1; }
grep -E '^(FAIL|SKIP|Framework for Stata tests|  (passed|failed|skipped):|TESTS FAILED|ALL TESTS PASSED)' "$log" || :
if grep -q fw_test_user_token "$log"; then
    echo "Test token found in log" >&2
    exit 1
fi
echo "token-leaks: 0"
grep -Eq '^  failed: +0[[:space:]]*$' "$log" &&
    grep -Eq '^ALL TESTS PASSED[[:space:]]*$' "$log" &&
    ! grep -Eq '^(FAIL|TESTS FAILED)' "$log" ||
    { echo "Stata tests failed or did not finish" >&2; exit 1; }
