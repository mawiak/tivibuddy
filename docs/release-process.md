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

The sync server is versioned on its own: `server/pubspec.yaml` holds its version and
`server/CHANGELOG.md` its changes. App releases never build a server image.

`.github/workflows/server-image.yml` builds the image for `linux/amd64` and `linux/arm64` and
publishes it as `ghcr.io/mawiak/tivibuddy-server`:

| Event                                                            | Tags                     |
|------------------------------------------------------------------|--------------------------|
| Push to `develop` that changes `server/`, `packages/tivibuddy_sync/` or the workflow | `edge`                   |
| Tag `server-vX.Y.Z` (must match `server/pubspec.yaml`)           | `X.Y.Z`, `X.Y`, `latest` |

The binary reports the version (`/api/v1/info`): `X.Y.Z` for a release, `X.Y.Z-edge.<commit>`
for `edge`. Changes of the shared sync package count as server changes, because the server is
built from it.

To release the server: move the `Unreleased` section of `server/CHANGELOG.md` to the new
version, set the version in `server/pubspec.yaml`, commit
(`chore(server): release X.Y.Z`), then tag and push:

    git tag server-vX.Y.Z && git push origin develop server-vX.Y.Z

No GitHub release is created for the server, so "latest release" stays the app (the in-app
update and the Downloader link depend on it). Users of the Compose file update with
`docker compose pull && docker compose up -d`, or pin `TIVIBUDDY_VERSION` to a release.

The package on the GitHub Container Registry has to be public once (package settings), so a NAS
can pull it without signing in.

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
