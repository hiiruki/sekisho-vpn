#!/bin/sh
# Prints the version of this checkout, as SemVer: "1.7.0" exactly at the clean v1.7.0 tag, else the next version as a
# pre-release, which sorts above the last release and below the coming one: "1.7.0-dev.3+abc1234" three commits after
# v1.6.0, "1.7.0-dev.3+abc1234.dirty" with uncommitted changes on top.
# The next version follows the Conventional Commits since the tag: breaking → major, feat → minor, others → patch.
# Uncommitted changes have no type yet and count as a feature.
set -e
TAG=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null) || { echo 0.0.0-dev; exit; } # CI's shallow checkout
N=$(git rev-list --count "$TAG..HEAD")
DIRTY=
git diff --quiet HEAD || DIRTY=.dirty
IFS=. read -r MAJOR MINOR PATCH <<END
${TAG#v}
END
if [ "$N" = 0 ] && [ -z "$DIRTY" ]; then
  echo "$MAJOR.$MINOR.$PATCH"
  exit
fi
SUBJECTS=$(git log --no-merges --format=%s "$TAG..HEAD")
BODIES=$(git log --no-merges --format=%b "$TAG..HEAD")
if echo "$SUBJECTS" | grep -qE '^[a-z]+(\([^)]*\))?!: ' || echo "$BODIES" | grep -q 'BREAKING CHANGE'; then
  NEXT=$((MAJOR + 1)).0.0
elif [ -n "$DIRTY" ] || echo "$SUBJECTS" | grep -qE '^feat(\([^)]*\))?: '; then
  NEXT=$MAJOR.$((MINOR + 1)).0
else
  NEXT=$MAJOR.$MINOR.$((PATCH + 1))
fi
echo "$NEXT-dev.$N+$(git rev-parse --short HEAD)$DIRTY"
