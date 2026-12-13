#!/usr/bin/env bash
# Works out the next sync server release from Conventional Commits and
# writes its changelog (see docs/release-process.md).
#
# Usage: tool/server_release.sh [--apply]
#
# Looks at the commits since the last server-vX.Y.Z tag that touch the
# server or the shared sync package:
#   feat                     minor version (new features)
#   fix, perf                patch version
#   "!" or BREAKING CHANGE   major version (minor while below 1.0.0)
#   anything else            no release
#
# Prints "version=X.Y.Z" (empty when there is nothing to release) and
# "notes=<file>" with the release notes. With --apply it also sets the
# version in server/pubspec.yaml and adds the section to server/CHANGELOG.md.

set -euo pipefail

apply=false
[[ "${1:-}" == "--apply" ]] && apply=true

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${root}"
paths=(server packages/tivibuddy_sync)
pubspec=server/pubspec.yaml
changelog=server/CHANGELOG.md
repo_url="https://github.com/mawiak/tivibuddy"

last_tag="$(git tag --list 'server-v*' --sort=-v:refname | head -1)"
if [[ -n "${last_tag}" ]]; then
  current="${last_tag#server-v}"
  range="${last_tag}..HEAD"
else
  # First release: the version in pubspec.yaml, all history so far.
  current=""
  range="HEAD"
fi

bump=none   # none < patch < minor < major
added=()
changed=()
fixed=()
breaking=()

rank() { case "$1" in none) echo 0 ;; patch) echo 1 ;; minor) echo 2 ;; major) echo 3 ;; esac; }
raise() { [[ $(rank "$1") -gt $(rank "${bump}") ]] && bump="$1"; return 0; }

pattern='^([a-z]+)(\([^)]*\))?(!)?: (.+)$'
while IFS=$'\x1f' read -r -d $'\x1e' sha subject body; do
  sha="${sha#$'\n'}"
  [[ "${subject}" =~ ${pattern} ]] || continue
  type="${BASH_REMATCH[1]}"
  bang="${BASH_REMATCH[3]}"
  text="${BASH_REMATCH[4]}"
  # Release commits of this script never count.
  [[ "${type}" == "chore" && "${text}" == release* ]] && continue
  first="$(printf '%s' "${text:0:1}" | tr '[:lower:]' '[:upper:]')"
  entry="${first}${text:1} ([${sha:0:7}](${repo_url}/commit/${sha}))"
  if [[ -n "${bang}" || "${body}" == *"BREAKING CHANGE"* ]]; then
    raise major
    breaking+=("${entry}")
  fi
  case "${type}" in
    feat) raise minor; added+=("${entry}") ;;
    fix) raise patch; fixed+=("${entry}") ;;
    perf) raise patch; changed+=("${entry}") ;;
  esac
done < <(git log --reverse --format='%H%x1f%s%x1f%b%x1e' ${range} -- "${paths[@]}")

if [[ "${bump}" == none ]]; then
  echo "version="
  exit 0
fi

if [[ -z "${current}" ]]; then
  version="$(sed -n 's/^version: *//p' "${pubspec}")"
else
  IFS=. read -r major minor patch <<<"${current}"
  # Below 1.0.0 breaking changes raise the minor version (SemVer 0.x).
  [[ "${bump}" == major && "${major}" == 0 ]] && bump=minor
  case "${bump}" in
    major) version="$((major + 1)).0.0" ;;
    minor) version="${major}.$((minor + 1)).0" ;;
    patch) version="${major}.${minor}.$((patch + 1))" ;;
  esac
fi

notes="$(mktemp)"
{
  section() {
    local title="$1"
    shift
    [[ $# -eq 0 ]] && return
    printf '### %s\n\n' "${title}"
    printf -- '- %s\n' "$@"
    printf '\n'
  }
  section "Breaking changes" ${breaking[@]+"${breaking[@]}"}
  section "Added" ${added[@]+"${added[@]}"}
  section "Changed" ${changed[@]+"${changed[@]}"}
  section "Fixed" ${fixed[@]+"${fixed[@]}"}
} >"${notes}"

if [[ "${apply}" == true ]]; then
  sed -i.bak "s/^version: .*/version: ${version}/" "${pubspec}" && rm "${pubspec}.bak"
  today="$(date -u +%Y-%m-%d)"
  awk -v heading="## [${version}] - ${today}" -v notes="${notes}" '
    # The generated section goes on top of the previous releases; a
    # hand-written "Unreleased" section is replaced by it.
    /^## \[Unreleased\]/ { skip = 1; next }
    /^## \[/ && !done { print heading "\n"; while ((getline line < notes) > 0) print line; done = 1; skip = 0 }
    skip { next }
    { print }
    END { if (!done) { print "\n" heading "\n"; while ((getline line < notes) > 0) print line } }
  ' "${changelog}" >"${changelog}.new"
  mv "${changelog}.new" "${changelog}"
fi

echo "version=${version}"
echo "notes=${notes}"
