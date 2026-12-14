#!/bin/bash
# Every change merged into main must bump MARKETING_VERSION (project.yml): an already released version
# would otherwise get its DMG replaced while Sparkle never offers it to people who already have it.
# Fails if the version is not greater than the latest release tag (v<version>, pre-releases ignored),
# or has no section in CHANGELOG.md.
#   scripts/check_version.sh            # compare against tags on origin
#   ALLOW_SHA=<commit> scripts/check_version.sh   # also OK if v<version> already points at <commit> (re-run)
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(sed -nE 's/^ *MARKETING_VERSION: *"?([^"]+)"?.*/\1/p' project.yml | head -1)"
[ -n "$version" ] || { echo "::error file=project.yml::MARKETING_VERSION not found"; exit 1; }

# Release tags only (v1.2.3); pre-release tags have a suffix (v1.2.3-branch-sha).
tags="$(git ls-remote --tags --refs origin 'v*' | sed -E 's#^([0-9a-f]+)[[:space:]]+refs/tags/v#\1 #' \
        | grep -E ' [0-9]+(\.[0-9]+)*$' || true)"
latest="$(cut -d' ' -f2 <<<"$tags" | sort -V | tail -1)"
released_sha="$(awk -v v="$version" '$2 == v { print $1 }' <<<"$tags")"

if [ -n "$released_sha" ]; then
    if [ -n "${ALLOW_SHA:-}" ] && [ "$released_sha" = "$ALLOW_SHA" ]; then
        echo "Version $version is already released from this commit (re-run)."
    else
        echo "::error file=project.yml::Version $version is already released (v$version). Bump MARKETING_VERSION in project.yml and add a '## <version>' section to CHANGELOG.md."
        exit 1
    fi
elif [ -n "$latest" ] && [ "$(printf '%s\n%s\n' "$latest" "$version" | sort -V | tail -1)" != "$version" ]; then
    echo "::error file=project.yml::Version $version is lower than the latest release v$latest. Bump MARKETING_VERSION above $latest."
    exit 1
fi

if ! scripts/release_notes.sh "$version" > /dev/null; then
    echo "::error file=CHANGELOG.md::No '## $version' section in CHANGELOG.md. Add release notes for this version."
    exit 1
fi

echo "Version $version (latest release: ${latest:-none}), CHANGELOG.md has a section for it."
