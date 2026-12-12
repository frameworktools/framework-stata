#!/bin/sh
# Exercise the shared local and remote exit-status check without Stata.
set -eu
cd "$(dirname "$0")/.."
log=$(mktemp)
trap 'rm -f "$log"' EXIT
expect_failure() {
    if sh scripts/check-test-log.sh "$log" >/dev/null 2>&1; then
        echo "Unexpected success for $1" >&2
        exit 1
    fi
}
expect_failure "empty log"
printf '%s\n' '  failed:  0' > "$log"
expect_failure "interrupted suite"
printf '%s\n' 'ALL TESTS PASSED' >> "$log"
sh scripts/check-test-log.sh "$log" >/dev/null
printf '%s\n' 'fw_test_user_token' >> "$log"
expect_failure "leaked token"
printf '%s\n' 'FAIL (rc=9) regression' '  failed:  1' 'TESTS FAILED' > "$log"
expect_failure "failed assertion"
echo "Test log checks passed"
