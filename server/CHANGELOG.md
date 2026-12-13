# Changelog of the sync server

The sync server has its own version (`server/pubspec.yaml`) and is released with tags
`server-vX.Y.Z`, independent of the app. Format: [Keep a Changelog](https://keepachangelog.com),
versions: [Semantic Versioning](https://semver.org).

## [Unreleased]

### Added

- Household accounts with open, invite or closed registration, device sessions and a sign-in
  lock after repeated failures.
- Push and pull of records with per-field last-write-wins merge and ordered change numbers.
- End-to-end encrypted playlist passwords (the server stores only sealed values).
- Operator commands: `invite`, `accounts`, `reset-password`, `delete-account`.
- Docker image for amd64 and arm64, Compose file for a NAS.
