# Roadmap

Implementation order agreed with the project owner. Status values: `planned`, `in progress`,
`done`.

| #  | Milestone                                                              | Status      |
|----|------------------------------------------------------------------------|-------------|
| 0  | Repository skeleton, guidelines, documentation                         | done        |
| 1  | App scaffold, workspace, theme, TV focus, i18n, adb deploy script      | done        |
| 2  | User profiles (CRUD), profile picker, avatars, PIN, default profile    | done        |
| 3  | Xtream Codes playlists (CRUD) per profile, connection test             | done        |
| 4  | Settings (device and profile)                                          | done        |
| 5  | Live TV: catalog, categories, channels, player, zapping, now/next      | done        |
| 6  | EPG grid (TV guide) with XMLTV loading                                 | done        |
| 7  | VOD movies: categories, grid, detail, playback, resume, favorites      | done        |
| 8  | VOD series: seasons, episodes, progress, watched state                 | done        |
| 8a | Player engines: better_player (Media3) on Android with media_kit fallback | in progress |
| 9  | Metadata enrichment from key-less sources                              | planned     |
| 10 | Sync server (Dart, PostgreSQL, Docker) and client sync                 | done        |
| 11 | CI and release builds for all platforms (Android done, others later)   | in progress |
| 12 | M3U playlists, external XMLTV, catch-up, keyed metadata sources        | planned     |

Notes:

- Data models from milestone 2 on already carry the fields needed for sync (stable UUIDs,
  updated-at timestamps, soft-delete flags), so milestone 10 does not require migrations of
  existing semantics.
- Each milestone is tested on a Fire TV before it is marked `done`.
- Milestone 11 publishes a universal Android APK (all ABIs, agreed 2026-11-14) next to the
  per-ABI APKs, plus a proper release signing key instead of the debug key.
- Milestone 10 follows `docs/sync.md` in four steps: shared package (clock, merge, crypto),
  server with Docker image, app sync engine and account screen, end-to-end tests and NAS guide.
- Open item for web support: add `sqlite3.wasm` and `drift_worker.js` to `app/web/`.

## Backlog of detail features

Agreed with the owner on 2026-11-11: basics of every area first, details afterwards. Nothing
here may be dropped silently; when an item is implemented, remove it here and mention it in
`CHANGELOG.md`. Check this list when planning each milestone.

Live TV and player:

- Remember the chosen audio and subtitle track per channel or title; preferred audio and
  subtitle languages per profile (SET-2). Low priority for the owner (2026-11-14).
- Optional second playback engine (ExoPlayer / Media3) for instant audio track switching
  (mpv pauses about half a second for its refresh seek) and for audio passthrough on devices
  that do not play mpv's IEC 61937 stream, such as the Fire TV Stick 4K Max.
- Player options in the OSD: aspect ratio / zoom, playback speed for VOD, stream info
  (codec, resolution, bitrate), sleep timer.
- Buffer size as a device setting (SET-1); automatic software fallback when the hardware
  decoder fails (the decoder mode itself is a setting since 2026-11-15).
- Favorites for channels and a favorites category; recently watched channels.
- Channel number input with the remote; previous channel across channel lists.
- Catch-up / timeshift (LIVE-3), past programmes in the guide.
- Reminders and programme details for future programmes in the guide; guide search.
- Category order and hidden categories per profile (SET-2); hidden channels.
- Optional: hide the side menu entirely in the guide; autoplay the last channel in the
  preview on start; long-press context menus (UI-1).
- HLS output option and configurable user agent per playlist.
- Gzip-compressed XMLTV, external XMLTV sources (PL-3).

- Impeller is switched off on Android because the video texture shows green or black with
  Impeller on Vulkan (Nvidia Shield); Flutter deprecates the opt-out, so check media_kit and
  Impeller again with every Flutter upgrade.

- Touch: tapping a programme in the guide does not play it yet (seen on the phone emulator).

- Watch live stalls with Media3 (ZDF stalled twice on 2026-11-19); raise the live buffer
  (1 s to start, 2 s after a stall) if logs show empty buffers often.

VOD and general:

- In-app updates for other platforms once they have releases (agreed 2026-11-22): iOS only
  through TestFlight or the App Store (Apple forbids self-updates), macOS with Sparkle,
  Windows with WinSparkle (both need installer packages), Linux as an "update available"
  notice with a link.

- Export and import of profiles, playlists, settings and progress (file in Download and
  transfer over the local network), agreed 2026-11-21.

- Search: case-insensitive umlauts, search in plot and cast, recent searches.
- Series: automatic next episode at the end, mark episodes or seasons watched by hand,
  context menu on posters (favorite, watched) in the grids.
- Metadata enrichment and caching (milestone 9).

Sync (after milestone 10, tested on Fire TV, macOS and a Synology NAS on 2026-12-13):

- Device list in the app (show and sign out devices) and changing the account password; the
  server API exists (`/api/v1/devices`, `/api/v1/auth/password`).
- Clean up tombstones of deleted records on devices and server.
- Instant updates between devices that are open at the same time (push channel), only if the
  five-minute interval turns out to be too slow.
- Run the app-to-server end-to-end test (`server_e2e_test.dart`) in CI.
- Signed macOS builds: check the keychain choice (login keychain, see `secure_storage.dart`).
- Synchronize channel favorites and recently watched channels once they exist.
