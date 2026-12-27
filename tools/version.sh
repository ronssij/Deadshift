#!/bin/sh
# Prints the version that CHANGELOG.md adds up to, for example 1.6.0. Nothing to bump by hand:
#   the first release of a version is <V>.0.0
#   a release that adds, changes or removes something raises the second number
#   a release with only fixes raises the third
# [Unreleased] counts as the next release once something is in it.
#   ./tools/version.sh <V> [changelog]
set -e
[ -n "$1" ] || { echo "usage: $0 <V> [changelog]" >&2; exit 1; }
awk -v v="$1" '
	/^## / { on = index($0, "## [v" v "-") == 1 || index($0, "## [Unreleased]") == 1; if (on) n++; next }
	on && /^### (Fixed|Security)/ { if (!kind[n]) kind[n] = 1 }
	on && /^### (Added|Changed|Deprecated|Removed)/ { kind[n] = 2 }
	END {
		for (i = n; i > 0; i--) {  # oldest first
			if (!kind[i]) continue
			if (!any++) continue
			if (kind[i] == 2) { a++; b = 0 } else b++
		}
		print v "." a + 0 "." b + 0
	}' "${2:-$(dirname "$0")/../CHANGELOG.md}"
