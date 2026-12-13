# Sync

Optional: keeps profiles, playlists (with their passwords), profile settings and the progress
of movies and series equal on all devices of a household. Without an account everything stays
on the device (SYNC-1). The design is in [`docs/sync.md`](../sync.md), the server in
[`server/README.md`](../../server/README.md).

## Setting up

Settings, This device, **Sync**:

- **Sign in** to an existing household: server address (for example `http://nas:8080`), account
  name and password.
- **Create account**: the same, plus an invite code when the server asks for one. The password
  needs at least eight characters; without it, synced playlist passwords cannot be recovered.

Local data is merged into the account at the first sign-in: a profile with the same name and,
below it, a playlist with the same server and user name become one; for progress the newer
change wins per field (SYNC-10). The key derivation takes a moment on slow devices and runs in
a background isolate.

## While signed in

The settings entry shows the state: last sync, "server not reachable – changes are waiting",
or "signed out – please sign in again" when the device was removed or the password was reset
on the server. The sync screen offers **Sync now** and **Sign out**; signing out keeps the
data on the device.

When the app syncs is listed in [`docs/sync.md`](../sync.md#when-the-app-syncs). In short:
on start, on return to the app, shortly after changes, when a player closes and every five
minutes; movie and series pages fetch the latest progress when they open.

Every sync is logged (`sync ok: <in> in, <out> out, <ms> ms`, `sync offline`, `sync refused`),
so diagnostic reports show it.

## Code

- `features/sync/data`: `sync_schema.dart` (synchronized tables and triggers),
  `local_sync_store.dart` (stamps, outbox, merge, id renaming), `http_sync_remote.dart`,
  secure storage of the device token and data key.
- `features/sync/application`: `SyncService` (sign-in, one sync cycle),
  `SyncController` (when to sync, status for the UI).
- `features/sync/presentation`: the sync screen and `RefreshBeforePlayback`.
- Shared rules (clock, merge, crypto, API types): `packages/tivibuddy_sync`.

Tests: `test/features/sync` runs several devices against an in-memory server;
`server_e2e_test.dart` runs two devices against a real server when `SYNC_TEST_SERVER` is set.
