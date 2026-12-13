# Release process

## Commits

Commits follow [Conventional Commits](https://www.conventionalcommits.org/):

| Type       | Use for                                   | Version impact |
|------------|-------------------------------------------|----------------|
| `feat`     | New user-visible functionality            | minor          |
| `fix`      | Bug fixes                                 | patch          |
| `perf`     | Performance improvements                  | patch          |
| `refactor` | Code changes without behaviour change     | none           |
| `docs`     | Documentation only                        | none           |
| `test`     | Tests only                                | none           |
| `build`    | Build system, dependencies                | none           |
| `ci`       | CI configuration                          | none           |
| `chore`    | Maintenance                               | none           |

A `!` after the type or a `BREAKING CHANGE:` footer marks a breaking change (major, or minor
while below 1.0.0).

## Branches

- Until 1.0.0: all work on `develop`; 0.x releases are tagged there.
- From 1.0.0: `main` contains released versions only. Work happens in
  `feat/<name>` or `fix/<name>` branches merged into `develop`. A release merges `develop` into
  `main`.

## Versioning

Semantic Versioning, starting at `0.1.0`. Git tags use the form `vX.Y.Z`. The version in
`app/pubspec.yaml` matches the tag.

## Changelog

`CHANGELOG.md` follows Keep a Changelog. Changes are collected under `Unreleased` and moved to
a version section on release.

## Release builds

`.github/workflows/ci.yml` checks formatting, analysis and tests on every push to `develop` and
`main` and on pull requests.

`.github/workflows/release.yml` runs for a tag `vX.Y.Z` (the version must match
`app/pubspec.yaml`): it analyses, tests, builds a universal APK and APKs per ABI, signs them and
creates the GitHub release with the changelog section of that version as notes. The universal
APK is attached twice, as `tivibuddy-X.Y.Z-universal.apk` and as `tivibuddy.apk`, so

    https://github.com/mawiak/tivibuddy/releases/latest/download/tivibuddy.apk

always downloads the newest release. One Downloader code for that address serves all releases
(created by hand at aftv.news; there is no API). Started by hand, the workflow builds the same
APKs and keeps them as workflow artifacts without a release.

Releases carry the "Send log to developer" Telegram configuration from repository secrets and
the short commit id (`--dart-define=GIT_COMMIT`), which the about screen, the settings and
diagnostic reports show next to the version. Local builds pass `tool/git_commit.sh`, which adds
`-dirty` when the working tree has uncommitted changes.

Version codes are the seconds since 2026-01-01 (`tool/build_number.sh`), so every build, local
or CI, installs over older ones. Split APKs add up to 4000 for their ABI.

Other platforms (iOS, macOS, Windows, Linux, web) follow later.

## Sync server

The sync server is versioned and released on its own, automatically. App releases never build
a server, and server releases never become the "latest" GitHub release (the in-app update and
the Downloader link read that one).

`.github/workflows/server-release.yml` runs on every push to `develop` that touches `server/`,
`packages/tivibuddy_sync/`, `tool/server_release.sh` or the workflow:

1. `tool/server_release.sh` reads the Conventional Commits since the last `server-vX.Y.Z` tag
   that touch the server or the shared sync package (the server is built from it):

   | Commits                                   | Release                                  |
   |-------------------------------------------|------------------------------------------|
   | `feat`                                    | minor version                            |
   | `fix`, `perf`                             | patch version                            |
   | `type!:` or `BREAKING CHANGE` in the body | major version (minor while below 1.0.0)  |
   | only `docs`, `test`, `chore`, `ci`, ...   | no release, nothing is built             |

2. With a release: analyze and test against PostgreSQL, then a commit by
   `github-actions[bot]` (`chore(server): release X.Y.Z`) that sets the version in
   `server/pubspec.yaml` and adds the generated section to `server/CHANGELOG.md`, and the tag
   `server-vX.Y.Z`.
3. A GitHub release "Sync server X.Y.Z" (not marked latest) with the changelog section and
   Linux binaries for x64 and arm64 (`tivibuddy-server-X.Y.Z-linux-<arch>.tar.gz`, with
   `SHA256SUMS`).
4. The image `ghcr.io/mawiak/tivibuddy-server` for `linux/amd64` and `linux/arm64`, tagged
   `X.Y.Z`, `X.Y` and `latest`.

The first release takes the version in `server/pubspec.yaml` (0.1.0). The binary reports its
version at `/api/v1/info`; local builds report `dev`. Write commit subjects for server changes
so they read well in a changelog: they become its lines. `tool/server_release.sh` without
arguments shows the next version and its notes without changing anything.

The package on the GitHub Container Registry has to be public once (package settings), so a NAS
can pull it without signing in. Installation guides are in the
[wiki](https://github.com/mawiak/tivibuddy/wiki/Sync-Server) (source: `docs/wiki/`).

## Signing

APKs are signed with the TiviBuddy release key (`CN=TiviBuddy`). The first builds were signed
with a development key; APK Signature Scheme v3 key rotation lets installed apps update without
losing data: `tool/sign_release_apk.sh` signs with the old key (v2, for Android 8 and older)
and with the new key plus a lineage in which the old key approves the new one (v3, Android 9 and
newer, `--rotation-min-sdk-version 28`). Tested on a Fire TV Stick 4K Max: the update kept all
data and Android lists the old key as past signature.

The keys, the lineage and their passwords live in `~/.tivibuddy-release/` on the owner's machine
(`release.jks`, `legacy.p12`, `lineage.bin`, `passwords.txt`) and as repository secrets
(`RELEASE_KEYSTORE_BASE64`, `LEGACY_KEYSTORE_BASE64`, `ROTATION_LINEAGE_BASE64`,
`RELEASE_STORE_PASSWORD`, `LEGACY_STORE_PASSWORD`). They are never committed. Losing them means
no update can be installed over existing apps anymore, so the owner keeps a backup.

`tool/deploy_firetv.sh` and `tool/build_tester_apk.sh` sign the same way when the keys exist
locally; since the rotation, devices refuse APKs with only the development key.
