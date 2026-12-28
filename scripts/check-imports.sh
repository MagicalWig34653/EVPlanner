#!/usr/bin/env bash
set -euo pipefail

# Enforces docs/Architecture/02-DEPENDENCY-RULES.md's architecture boundaries
# via three checks:
#   1. Forbidden system-framework imports per module (SPM cannot restrict
#      these — they ship with the SDK, not as package dependencies).
#   2. The Package.swift target-dependency graph itself, against the same
#      allowed-dependency table. SPM structurally prevents an *import* of a
#      module a target doesn't depend on, but nothing stops an engineer from
#      declaring an illegal *target dependency* in Package.swift in the first
#      place (see ADR-0001's "Negative" consequence, which names this script
#      — "the CI check in ADR-0001's sibling enforcement" — as the mitigation
#      for exactly this gap).
#   3. Feature modules using MapKit's non-UI routing/search/geocoding APIs
#      (01-MODULES.md: feature modules may use MapKit's `Map` view type only;
#      MKDirections/MKLocalSearch/MKGeocoder are EVMapKitAdapters' concern).
#
# Written for bash 3.2 (macOS's default /bin/bash) — no associative arrays.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGE_PATH="$ROOT/Packages/EVPlannerKit"
SOURCES="$PACKAGE_PATH/Sources"

status=0

# ---------------------------------------------------------------------------
# Shared: fail loudly if there is nothing to check, rather than silently
# reporting success. Without this, a missing/renamed Sources directory would
# make bash's unmatched "$SOURCES"/*/ glob iterate once over the literal,
# unexpanded pattern string; grep on that nonexistent "directory" fails, is
# swallowed by `|| true`, and the script would print "OK" having checked
# nothing.
# ---------------------------------------------------------------------------
if [ ! -d "$SOURCES" ]; then
	echo "check-imports: ERROR — $SOURCES does not exist; nothing was checked."
	exit 1
fi

module_dirs=("$SOURCES"/*/)
if [ ! -d "${module_dirs[0]}" ]; then
	echo "check-imports: ERROR — no module directories found under $SOURCES; nothing was checked."
	exit 1
fi

# ---------------------------------------------------------------------------
# Check 1: forbidden system-framework imports
# ---------------------------------------------------------------------------

WATCHED_FRAMEWORKS="SwiftUI UIKit AppKit MapKit CoreLocation SwiftData CarPlay FoundationModels"

# Space-separated allow-list per module, taken from 02-DEPENDENCY-RULES.md's
# "May import" column. A module not listed here allows none of the watched
# frameworks. EVAppComposition is the composition root and may import
# everything, so it is skipped entirely below.
allowed_frameworks_for() {
	case "$1" in
		EVDesignSystem)
			echo "SwiftUI" ;;
		EVFeaturePlanning|EVFeatureTrip|EVFeatureLibrary|EVFeatureSettings)
			echo "SwiftUI MapKit" ;;
		EVPersistence)
			echo "SwiftData" ;;
		EVMapKitAdapters)
			echo "MapKit CoreLocation" ;;
		*)
			echo "" ;;
	esac
}

check_framework_imports() {
	for dir in "$SOURCES"/*/; do
		module="$(basename "$dir")"
		[ "$module" = "EVAppComposition" ] && continue

		allowed=" $(allowed_frameworks_for "$module") "

		for framework in $WATCHED_FRAMEWORKS; do
			case "$allowed" in
				*" $framework "*) continue ;;
			esac

			# A real import statement only ever starts at the true
			# beginning of a line (optionally preceded by attributes like
			# `@testable` or `@_exported`). Anchoring on ^ — not "import
			# ... framework anywhere in the line" — is what keeps this
			# from matching `// import MapKit` or
			# `let s = "import MapKit"`: neither has "import" at the
			# start of the line.
			#
			# An earlier version also treated any `;` mid-line as a
			# second statement start, to catch `import X; import Y` on
			# one line. That was wrong: a `;` inside a string or a
			# comment (e.g. `// note: with a semicolon; import MapKit`,
			# or `let s = "foo; import MapKit"`) is not a statement
			# separator, and grep cannot tell the difference without a
			# real comment/string tokenizer, so it produced false
			# positives. Same-line semicolon-joined imports are a known,
			# deliberately unhandled gap instead — swift-format and
			# Swift convention put one import per line, so this is not
			# expected to occur here.
			#
			# The optional (struct|class|...) group still catches
			# submodule-scoped imports like
			# `import struct MapKit.MKCoordinateRegion`. Known gap: a
			# multi-line /* ... */ block comment hiding an import is not
			# detected either.
			attr='(@[A-Za-z_][A-Za-z0-9_]*(\([^()]*\))?[[:space:]]+)*'
			kind='(struct|class|enum|protocol|typealias|func|var|let)?'
			pattern="^[[:space:]]*${attr}import[[:space:]]+${kind}[[:space:]]*$framework\\b"
			matches=$(grep -rnE "$pattern" "$dir" || true)
			if [ -n "$matches" ]; then
				echo "FORBIDDEN IMPORT: module '$module' must not import '$framework' (docs/Architecture/02-DEPENDENCY-RULES.md)"
				echo "$matches"
				status=1
			fi
		done
	done
}

# ---------------------------------------------------------------------------
# Check 2: Package.swift target-dependency graph
# ---------------------------------------------------------------------------

# Space-separated allow-list of target *dependencies* per module, matching
# the same 02-DEPENDENCY-RULES.md table as check 1 (upper bound — a target
# may declare fewer than its allowed dependencies, never more). "__UNKNOWN__"
# means the target isn't in docs/Architecture/01-MODULES.md's module catalog
# at all: fail loudly rather than silently skip it, so a newly added target
# is forced to get an explicit dependency rule here (and in the docs) before
# it can ship.
allowed_target_deps_for() {
	case "$1" in
		EVCore)
			echo "" ;;
		EVDomain)
			echo "EVCore" ;;
		EVApplication)
			echo "EVCore EVDomain" ;;
		EVPersistence|EVMapKitAdapters|EVChargingAPIClient)
			echo "EVCore EVDomain EVApplication" ;;
		EVDesignSystem)
			echo "EVCore" ;;
		EVFeaturePlanning|EVFeatureTrip|EVFeatureLibrary|EVFeatureSettings)
			echo "EVCore EVDomain EVApplication EVDesignSystem" ;;
		EVAppComposition)
			echo "EVCore EVDomain EVApplication EVPersistence EVMapKitAdapters EVChargingAPIClient EVDesignSystem EVFeaturePlanning EVFeatureTrip EVFeatureLibrary EVFeatureSettings" ;;
		*)
			echo "__UNKNOWN__" ;;
	esac
}

check_module_dependency_graph() {
	if ! command -v jq >/dev/null 2>&1; then
		echo "check-imports: ERROR — 'jq' is required for the Package.swift dependency-graph check but was not found."
		status=1
		return
	fi

	local package_json
	if ! package_json=$(swift package dump-package --package-path "$PACKAGE_PATH" 2>&1); then
		echo "check-imports: ERROR — 'swift package dump-package' failed; could not validate the module dependency graph."
		echo "$package_json"
		status=1
		return
	fi

	# Excludes only type == "test": docs/Architecture/02-DEPENDENCY-RULES.md's
	# table governs production module layering only. A test target's
	# dependencies are naturally just "the module(s) it tests" (and whatever
	# fixtures that needs) and are never restricted by that table, so
	# .testTarget entries — which SwiftPM always tags "test" — are excluded
	# here. Without this exclusion, adding a normal, expected test target
	# (e.g. EVDomainTests depending on EVDomain, per
	# docs/Architecture/07-TESTING-STRATEGY.md's `swift test` package-test
	# loop) would hit the "UNDOCUMENTED MODULE" branch below and fail every
	# subsequent slice's verify.sh run.
	#
	# Deliberately a deny-list of "test" rather than an allow-list of
	# "regular": SwiftPM also has "executable", "macro", "plugin", "binary",
	# and "system-library" target types. An allow-list of "regular" would
	# have silently exempted all of those from this check too — the same
	# silent-skip failure mode the "no targets found" guard immediately
	# below exists to prevent. A future non-test, non-regular target must
	# still hit "UNDOCUMENTED MODULE" until it's deliberately added to
	# allowed_target_deps_for(), not slip through unnoticed.
	local names
	names=$(echo "$package_json" | jq -r '.targets[] | select(.type != "test") | .name')
	if [ -z "$names" ]; then
		echo "check-imports: ERROR — 'swift package dump-package' reported no non-test targets; the module dependency graph check did not run."
		status=1
		return
	fi

	local name allowed deps dep
	while IFS= read -r name; do
		[ -z "$name" ] && continue

		allowed=" $(allowed_target_deps_for "$name") "
		if [ "$allowed" = " __UNKNOWN__ " ]; then
			echo "UNDOCUMENTED MODULE: target '$name' in Packages/EVPlannerKit/Package.swift has no entry in docs/Architecture/01-MODULES.md / this script's allowed_target_deps_for(). Add both before this target can ship."
			status=1
			continue
		fi

		# byName covers plain string-literal dependencies ("EVCore"); target
		# and product cover SwiftPM's other dependency-declaration forms
		# (.target(name:), .product(name:package:)) so an external package
		# dependency — which can never appear in the allow-list above — is
		# still caught here rather than silently skipped.
		deps=$(echo "$package_json" | jq -r --arg n "$name" '
			(.targets[] | select(.name == $n) | .dependencies[]?) as $d
			| ($d.byName[0]? // $d.target[0]? // $d.product[0]?)
			| select(. != null)
		')

		while IFS= read -r dep; do
			[ -z "$dep" ] && continue
			case "$allowed" in
				*" $dep "*) continue ;;
			esac
			echo "FORBIDDEN DEPENDENCY: target '$name' in Packages/EVPlannerKit/Package.swift declares a dependency on '$dep', which docs/Architecture/02-DEPENDENCY-RULES.md does not allow."
			status=1
		done <<< "$deps"
	done <<< "$names"
}

# ---------------------------------------------------------------------------
# Check 3: feature modules restricted to MapKit's SwiftUI `Map` view
# ---------------------------------------------------------------------------

# 01-MODULES.md: "MapKit (`Map` view type only, never `MKDirections` or
# `MKLocalSearch` — those are adapter concerns)". Geocoding is the same kind
# of adapter-only concern per ENGINEERING_BRIEF.md ("MapKit for maps, local
# search, geocoding, route geometry, and baseline directions" listed
# alongside directions as adapter-level capabilities), hence MKGeocoder is
# included too. Deliberately scoped to exactly what the docs name, not a
# broader "everything non-SwiftUI in MapKit" blacklist.
FORBIDDEN_MAPKIT_SYMBOLS="MKDirections MKLocalSearch MKGeocoder"
FEATURE_MODULE_DIRS="EVFeaturePlanning EVFeatureTrip EVFeatureLibrary EVFeatureSettings"

check_feature_module_mapkit_scope() {
	local module dir file stripped symbol hit
	for module in $FEATURE_MODULE_DIRS; do
		dir="$SOURCES/$module"
		[ -d "$dir" ] || continue

		while IFS= read -r file; do
			[ -z "$file" ] && continue

			# Strip same-line `//` comments before matching — a
			# heuristic, not a tokenizer. Unlike the import check above,
			# a forbidden symbol can legitimately appear anywhere on a
			# line (a type annotation, a call), not just at line-start,
			# so this check cannot use the same anchoring trick. Instead:
			# a `//` inside a string literal gets stripped too, which
			# only weakens detection (never a false positive, since we
			# only ever remove text, never add a match). Multi-line
			# /* ... */ comments are a known, unhandled gap — same
			# posture as the import checker's documented limitation.
			stripped="$(sed -E 's#//.*$##' "$file")"

			for symbol in $FORBIDDEN_MAPKIT_SYMBOLS; do
				hit=$(echo "$stripped" | grep -nE "\\b$symbol\\b" || true)
				if [ -n "$hit" ]; then
					echo "FORBIDDEN MAPKIT API: '$file' uses '$symbol' — docs/Architecture/01-MODULES.md reserves this for EVMapKitAdapters; feature modules may only use MapKit's SwiftUI \`Map\` view type."
					echo "$hit" | while IFS= read -r hit_line; do
						echo "  $hit_line"
					done
					status=1
				fi
			done
		done < <(find "$dir" -name '*.swift')
	done
}

check_framework_imports
check_module_dependency_graph
check_feature_module_mapkit_scope

if [ "$status" -eq 0 ]; then
	echo "check-imports: OK — no forbidden imports, dependency-graph violations, or out-of-scope MapKit usage found."
fi

exit $status
