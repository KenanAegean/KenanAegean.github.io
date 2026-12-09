#!/bin/sh
# Bump the shared cache-busting version everywhere it appears.
#
#   sh .githooks/bump-version.sh            # 3.6.18 -> 3.6.19
#   sh .githooks/bump-version.sh 3.7.0      # set an exact version
#   sh .githooks/bump-version.sh --index    # (used by the pre-commit hook) also
#                                           # update the staged copies, without
#                                           # staging any other unstaged edits
#
# Places updated:
#   - ?v=X.Y.Z tags in index.html, cv.html and projects/*.html
#   - versions.css / versions.js / versions.data in assets/data/site-config.json
#   - the Version badge in README.md

set -e
cd "$(git rev-parse --show-toplevel)"

CONFIG=assets/data/site-config.json
SEMVER='[0-9]+\.[0-9]+\.[0-9]+'

UPDATE_INDEX=0
NEW=""
for arg in "$@"; do
    case "$arg" in
        --index) UPDATE_INDEX=1 ;;
        *) NEW="$arg" ;;
    esac
done

CURRENT=$(sed -nE 's/.*"js"[[:space:]]*:[[:space:]]*"([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p' "$CONFIG" | head -n 1)
if [ -z "$CURRENT" ]; then
    echo "bump-version: could not read versions.js from $CONFIG" >&2
    exit 1
fi

if [ -z "$NEW" ]; then
    MAJOR=$(echo "$CURRENT" | cut -d. -f1)
    MINOR=$(echo "$CURRENT" | cut -d. -f2)
    PATCH=$(echo "$CURRENT" | cut -d. -f3)
    NEW="$MAJOR.$MINOR.$((PATCH + 1))"
fi

if ! echo "$NEW" | grep -Eq "^$SEMVER\$"; then
    echo "bump-version: '$NEW' is not a version like 1.2.3" >&2
    exit 1
fi

# Rewrites one file's version strings, reading stdin and writing stdout.
rewrite() {
    case "$1" in
        "$CONFIG")
            sed -E "s/(\"(css|js|data)\"[[:space:]]*:[[:space:]]*\")$SEMVER\"/\1$NEW\"/" ;;
        README.md)
            sed -E "s/(badge\/Version-)$SEMVER-/\1$NEW-/" ;;
        *)
            sed -E "s/(\?v=)$SEMVER/\1$NEW/g" ;;
    esac
}

for file in index.html cv.html projects/*.html "$CONFIG" README.md; do
    [ -f "$file" ] || continue

    tmp="$file.bump.tmp"
    rewrite "$file" < "$file" > "$tmp" && cat "$tmp" > "$file" && rm -f "$tmp"

    # Update the staged copy too, so a commit carries the new version even when
    # the file has other unstaged edits (those stay unstaged).
    if [ "$UPDATE_INDEX" = 1 ] && git cat-file -e ":$file" 2>/dev/null; then
        mode=$(git ls-files -s -- "$file" | cut -d' ' -f1)
        blob=$(git show ":$file" | rewrite "$file" | git hash-object -w --stdin)
        git update-index --cacheinfo "$mode,$blob,$file"
    fi
done

echo "Version: $CURRENT -> $NEW"
