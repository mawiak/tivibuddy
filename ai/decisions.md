# Decisions

Decisions agreed with the project owner. Do not reopen them without the owner asking.

| Date       | Topic               | Decision                                                                  |
|------------|---------------------|---------------------------------------------------------------------------|
| 2026-11-11 | Client stack        | Flutter (Dart) with media_kit (libmpv / FFmpeg) as player                 |
| 2026-11-11 | State and data      | Riverpod, go_router, drift (SQLite), streaming parsers in isolates        |
| 2026-11-11 | Sync architecture   | Own API service in Dart with PostgreSQL, Docker image, in `server/`       |
| 2026-11-11 | Sync authentication | One household account per installation, profiles below it                 |
| 2026-11-11 | Credentials         | Playlist passwords synced encrypted, stored locally in secure storage     |
| 2026-11-11 | Minimum hardware    | Fire TV Stick Lite (armv7, about 1 GB RAM, Fire OS 7)                     |
| 2026-11-11 | License             | GPL-3.0                                                                   |
| 2026-11-11 | Avatars             | Bundled avatar set plus custom image where a file picker exists           |
| 2026-11-11 | Profile protection  | Optional 4-digit PIN per profile, parental controls later                 |
| 2026-11-11 | Settings scope      | Mixed: device settings and per-profile settings (see SET-1, SET-2)        |
| 2026-11-11 | Sources             | Xtream Codes first, provider abstraction for M3U and XMLTV later          |
| 2026-11-11 | Test deployment     | adb script for Fire TV now, GitHub Actions release builds later           |
| 2026-11-11 | Git and releases    | `develop` until first release, Conventional Commits, SemVer, changelog    |
| 2026-11-11 | Web support         | Best effort, browser codec and CORS limitations accepted                  |
| 2026-11-11 | Metadata            | Key-less sources first (TVmaze, Wikidata, Cinemeta), keyed sources later  |
| 2026-11-11 | Application ID      | `io.github.mawiak.tivibuddy` (Android package, iOS/macOS bundle ID)       |
| 2026-11-11 | Default profile PIN | A default profile with PIN asks for it directly on start, back shows picker |
| 2026-11-11 | Bundled avatars     | Drawn from icons and colours, no image assets                             |
| 2026-11-11 | Hosting             | GitHub `mawiak/tivibuddy`, private until the owner decides otherwise      |
| 2026-11-11 | Settings scope M4   | Framework, language, start profile, about; feature settings grow with features |
| 2026-11-11 | App language        | Per profile (system default), options read from ARB files                 |
| 2026-11-11 | Order after settings | Live TV and EPG before VOD (core use case, player and data risk first) |
| 2026-11-11 | Live TV layout      | The guide is the live TV view: details (preview while playing), grid; left or back from the current programme opens the categories column on the selected category, pushing the grid; back from the player returns to it |
| 2026-11-15 | Tester logs         | Sent on request to the owner's Telegram bot; token and chat id only in tester builds (`--dart-define`) |
| 2026-11-15 | Test device         | The owner's device is a Fire TV Stick 4K Max (32-bit Fire OS 7); the Lite stays the untested minimum |
| 2026-11-15 | Log privacy         | Credentials are redacted; the provider host name stays in tester logs     |
| 2026-11-19 | Player engines      | Engines behind `PlaybackEngine` with automatic fallback: Android better_player (Media3) first, then media_kit (libmpv); other platforms media_kit; every choice and fallback is logged |
| 2026-11-19 | better_player       | Evaluated in a spike first (TS/MKV, passthrough, track switching, errors, performance); own Media3 plugin if it fails |
| 2026-11-19 | Media3 engine       | Own Media3 plugin in the app; better_player dropped (never reports endless MPEG-TS live streams as ready, hides codec details) |
| 2026-11-21 | Hosting             | Repository public (author e-mail in the history kept as is)                |
| 2026-11-21 | Signing             | New release key `CN=TiviBuddy` with v3 key rotation from the development key, so installed apps update |
| 2026-11-21 | Release builds      | GitHub Actions on tags `vX.Y.Z`, releases on GitHub, stable `releases/latest/download/tivibuddy.apk` for one Downloader code |
| 2026-11-21 | Backup              | Settings export and import as an own feature after the pipeline (file and network transfer) |
| 2026-11-21 | Branching           | `develop` only until 1.0.0, 0.x releases tagged there; `main` and feature branches from 1.0.0 |
| 2026-11-21 | Version display     | About screen, settings and diagnostic reports show version and short commit id (`-dirty` for local changes) |
| 2026-11-22 | Guide selection     | Select plays a channel in the preview; select on the channel in the preview opens full screen |
| 2026-11-22 | In-app updates      | Android first: check GitHub releases, download the APK for the device ABI, open the system installer; other platforms later (see roadmap) |
| 2026-12-13 | Sync conflicts      | Last write wins per field by hybrid logical clock stamped on the device (replaces server timestamps in SYNC-7) |
| 2026-12-13 | Sync first sign-in  | Merge local and server data: same profile name and same playlist server/user become one |
| 2026-12-13 | Sync passwords      | Playlist passwords end-to-end encrypted with a key derived from the account password; a forgotten password loses only them |
| 2026-12-13 | Sync accounts       | Registration mode per server: open, invite codes, closed                   |
| 2026-12-13 | Sync timing         | Sync on start, resume, 2 s after changes (30 s while playing), player close and background, network back, every 5 min; detail pages pull first |
| 2026-12-13 | Sync recording      | Field changes recorded by SQLite triggers, also without an account (nothing is sent until one exists) |
| 2026-12-13 | First start         | Welcome choice: new profile or connect to a sync server, marked as not the IPTV provider |
| 2026-12-13 | Server releases     | Own version and tags `server-vX.Y.Z` (image X.Y.Z, X.Y, latest); develop server changes publish edge; no GitHub release for the server |
| 2026-12-13 | Server releases (2) | Automatic from Conventional Commits touching server or sync package: version, changelog, tag `server-vX.Y.Z`, GitHub release with Linux binaries (never latest), image X.Y.Z, X.Y, latest; replaces manual tags and edge |
