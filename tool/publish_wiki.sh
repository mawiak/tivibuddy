#!/usr/bin/env bash
# Publishes docs/wiki/ to the GitHub wiki of the repository. The pages are
# maintained in the repository (DOC-2); the wiki is a copy for readers.
#
# Usage: tool/publish_wiki.sh
# Needs push access through git (for example `gh auth setup-git`) and the
# wiki enabled with at least one page created once in the web interface.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo="$(cd "${root}" && gh repo view --json nameWithOwner --jq .nameWithOwner)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

git clone --quiet "https://github.com/${repo}.wiki.git" "${work}/wiki"
# Pages removed from docs/wiki/ disappear from the wiki as well.
find "${work}/wiki" -maxdepth 1 -name '*.md' -delete
cp "${root}"/docs/wiki/*.md "${work}/wiki/"

cd "${work}/wiki"
git add -A
if git diff --cached --quiet; then
  echo "Wiki is up to date"
  exit 0
fi
commit="$(cd "${root}" && git rev-parse --short HEAD)"
git -c user.name="$(cd "${root}" && git config user.name)" \
  -c user.email="$(cd "${root}" && git config user.email)" \
  commit --quiet -m "docs: update from ${commit}"
git push --quiet origin HEAD
echo "Published https://github.com/${repo}/wiki"
