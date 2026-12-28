#!/usr/bin/env bash
# Fails if the tracked tree contains something that must not be published.
set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
# Without git nothing would be scanned, so do not report success.
git rev-parse --is-inside-work-tree >/dev/null || exit 1
failed=0

report() {
	if [ -n "$2" ]; then
		printf 'check-publishable: %s\n%s\n' "$1" "$2"
		failed=1
	fi
}

# Prints only locations, never the matched value.
report "Apple developer team ID" "$(git grep -nIE \
	'(DEVELOPMENT_TEAM(\[[^]]*\])?"?|DevelopmentTeam) *= *"?[A-Z0-9]{10}' | cut -d: -f1,2)"
report "personal home directory path" "$(git grep -nIE '/Users/[A-Za-z0-9._-]+' | cut -d: -f1,2)"
# Invented station IDs are 999000xxx; anything else may be a real GoingElectric entry.
report "GoingElectric station ID that is not an invented 999000xxx one" "$(git grep -nIoE \
	-e 'stromtankstellen/([^"/ )]+/)*[0-9]+' \
	-e '"ge_id" *: *"?[0-9]+' \
	-e 'upstream(Station)?ID: *"[0-9]{3,}' |
	grep -vE '[^0-9]999000[0-9]{3}$' | cut -d: -f1,2)"

if [ -n "$(git ls-files docs/ui/target-mockups)" ]; then
	echo "check-publishable: third-party mockup images are tracked"
	failed=1
fi
if ! grep -q "GNU AFFERO GENERAL PUBLIC LICENSE" LICENSE 2>/dev/null; then
	echo "check-publishable: LICENSE (AGPL-3.0) is missing"
	failed=1
fi

[ "$failed" -eq 0 ] && echo "check-publishable: OK"
exit "$failed"
