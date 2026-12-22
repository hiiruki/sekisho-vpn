#!/bin/sh
# Checks version.sh in a throwaway repository; run by check.sh.
set -e
VERSION_SH=$(cd "$(dirname "$0")" && pwd)/version.sh
DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT
cd "$DIR"
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
commit() { git commit -q --allow-empty "$@"; }
expect() { # the commit hash is replaced by "H"
  got=$("$VERSION_SH" | sed -E 's/\+[0-9a-f]+/+H/')
  [ "$got" = "$1" ] || { echo "version.sh: expected $1, got $got ($2)" >&2; exit 1; }
}
git init -q
echo a > f && git add f && commit -m "feat: first"
expect 0.0.0-dev "no tag"
git tag v1.6.9
expect 1.6.9 "at the tag"
echo b > f
expect 1.7.0-dev.0+H.dirty "uncommitted changes only"
git checkout -q f
commit -m "fix: b" && commit -m "docs: feat: not a feature"
expect 1.6.10-dev.2+H "fixes only"
commit -m "feat(app): c"
expect 1.7.0-dev.3+H "a feature"
echo c > f
expect 1.7.0-dev.3+H.dirty "a feature and uncommitted changes"
git checkout -q f
commit -m "refactor!: d"
expect 2.0.0-dev.4+H "breaking by !"
git tag -a v2.0.0 -m "2.0.0"
expect 2.0.0 "at an annotated tag"
commit -m "fix: e" -m "BREAKING CHANGE: e"
expect 3.0.0-dev.1+H "breaking by footer"
