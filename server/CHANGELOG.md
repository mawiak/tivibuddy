# Changelog of the sync server

The sync server has its own version (`server/pubspec.yaml`), independent of the app. Releases
are made automatically from Conventional Commits that touch the server or the shared sync
package (`tool/server_release.sh`), tagged `server-vX.Y.Z`. Format:
[Keep a Changelog](https://keepachangelog.com), versions:
[Semantic Versioning](https://semver.org). Do not edit released sections by hand.

## [0.2.0] - 2026-12-13

### Added

- Log an invite code for the first household ([7a003b3](https://github.com/mawiak/tivibuddy/commit/7a003b34604ed951c82ed64f025823b5aa647ea3))

## [0.1.0] - 2026-12-13

### Added

- Add the shared sync contract package ([d689dcb](https://github.com/mawiak/tivibuddy/commit/d689dcb105c2cf3c59dbf0c44d6a712a255ac905))
- Require the current password to change it ([617f18a](https://github.com/mawiak/tivibuddy/commit/617f18a18476abe7214c921aba2f6653ddab9a0a))
- Add the sync server ([a69fcc8](https://github.com/mawiak/tivibuddy/commit/a69fcc88b41e252b80b851ae44e67ff4c5dc1485))
- Add the client sync service ([85d1ca4](https://github.com/mawiak/tivibuddy/commit/85d1ca438521d3e3e6304163d34391faeb9901ff))

