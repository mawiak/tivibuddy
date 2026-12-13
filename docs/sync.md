# Sync design

TiviBuddy works fully offline. Sync is optional: a household account on a self-hosted sync
server keeps profiles, playlists, profile settings and viewing state equal on all devices of
the household (SYNC-1 to SYNC-10).

```
 device (Fire TV, phone, ...)               sync server (Docker)
+-----------------------------+          +-----------------------+
| SQLite: source of truth     |  push -> | Dart API, AOT binary  |---+
| outbox: unsent field edits  |  <- pull | stateless, scales out |   |  PostgreSQL
+-----------------------------+          +-----------------------+   |
                                          (any number of instances)--+
```

## Components

- `packages/tivibuddy_sync`: pure Dart package used by app and server. Hybrid logical clock,
  record and API types, the merge rule and the crypto helpers. The rules exist once and are
  tested once.
- `server/`: HTTP API (shelf) on PostgreSQL, compiled to a native binary and shipped as a
  small Docker image for amd64 and arm64.
- App: outbox, sync engine, account screen and status in the settings.

## What is synchronized

| Entity           | Synchronized fields                                                  |
|------------------|----------------------------------------------------------------------|
| profile          | name, avatar preset and image, PIN hash, sort order, deleted         |
| playlist         | profile, type, name, server URL, user name, encrypted password, sort order, deleted |
| profile setting  | profile, key, value, deleted                                          |
| movie state      | profile, playlist, stream, position, duration, watched, favorite, last watched |
| series state     | profile, playlist, series, favorite, last episode, last watched      |
| episode state    | profile, playlist, series, episode, position, duration, watched, last watched |

Not synchronized: catalogs, channels and EPG (they come from the provider), account status
of a playlist (each device asks the provider), and device settings such as decoder, engine,
frame rate matching or update checks, which are meant to differ per device.

## Identity of records

Every record has a UUID. Profiles and playlists get a random UUID v7 when they are created.
Records that are identified by their content get a UUID v5 derived from it, so two devices
that create the same record offline create the same id:

- movie state: profile id, playlist id, stream id
- series state: profile id, playlist id, series id
- episode state: profile id, playlist id, episode id
- profile setting: profile id, key

## Clock

Every field change carries a hybrid logical clock (HLC) stamp: wall time in milliseconds, a
counter and the device id. Stamps are totally ordered (time, then counter, then device id),
so every device and the server pick the same winner.

- The wall time is the device clock corrected by the offset to the server clock, measured
  on every sync and kept while offline. A device with a wrong clock still stamps changes
  with roughly the real time of the change.
- When a device receives stamps, its clock moves past the highest one, so its next change
  is newer than everything it has seen.
- The server does not accept stamps more than five minutes in the future: it stamps such a
  change with its own time and returns the new stamps, which the device takes over. A broken
  clock cannot win forever.

## Conflict rule

Last write wins per field, by HLC stamp (SYNC-7). The stamp is taken when the change is made
on the device, not when it reaches the server, so changes made offline are ordered by when
they happened.

| Situation                                                      | Result                          |
|----------------------------------------------------------------|---------------------------------|
| Device A watches series X, device B series Y at the same time  | Different records, no conflict  |
| A watches episode 1 offline, B watches episode 2, then sync    | Both episode states are kept; the series continues with the episode watched last |
| A and B continue the same episode offline                      | The position saved last wins    |
| A changes the playlist user name, B the playlist name          | Different fields, both kept     |
| A and B change the playlist user name                          | The change made last wins       |
| A deletes a profile, B renames it                              | What happened last wins; a deletion stays as a tombstone |

Deletions are soft (`deleted` field) and synchronized like any other field. Records below a
deleted profile or playlist are hidden by the app. Deleted records stay as tombstones on the
devices and the server; they are small, and removing them is a later step (see the roadmap).

## Protocol

All requests are HTTPS JSON below `/api/v1`, authenticated with a device token.

- `POST /sync/push` with up to 500 records, each with its changed fields and their stamps.
  The server merges field by field in one transaction per batch and answers with its clock
  and any replaced stamps.
- `GET /sync/pull?since=<cursor>&limit=<n>` returns the records that changed after the
  cursor, with all fields and stamps, ordered by change number, plus the next cursor and
  whether more is waiting.

The server stores records generically: it checks entity and field names, ids and sizes, but
not which fields an entity has. An older server therefore keeps working with a newer app
that synchronizes more.

Each household has a change counter. Every record the server stores gets the next number,
taken under a row lock of the household, so numbers are never committed out of order and a
pull never misses a change.

## When the app syncs

| Trigger                                         | Action                                         |
|-------------------------------------------------|------------------------------------------------|
| Start of the app, back in the foreground        | Pull, then push                                |
| Two seconds after a local change                | Push (and pull); at most every 30 s while a video plays in full screen, so a power cut loses little |
| A player closes, the app goes to the background | Push what is pending right away                |
| A movie or series detail page opens             | Pull, so the resume position includes other devices (skipped when the last pull is younger than ten seconds) |
| The network comes back after a failed sync      | Pull, then push                                |
| Every five minutes while the app runs           | Pull, then push                                |

A failed sync is retried after 5 s, 15 s, 1 min and then every 5 min. A cycle pulls and merges
first and pushes afterwards; both sides apply the same merge rule, so the order does not
change the result. Nothing runs while the app is closed: the outbox survives restarts and is
sent on the next start.

## Outbox

SQLite triggers on the synchronized tables (`sync_schema.dart`) write every change of a
synchronized column to `sync_fields`: entity, record, field, the device time of the change and
no stamp yet. Every write path is covered, including bulk updates. Before a sync the engine
gives these rows their hybrid logical clock stamps in the order the changes happened, so a
change made offline keeps its real time. Rows marked pending are the outbox; a push sends the
current values of their fields and clears the mark unless the field changed again meanwhile.

The playlist password lives in secure storage, outside the triggers; saving a playlist marks
it changed explicitly.

Changes are recorded even without an account, so the first sign-in sends correct field times;
nothing leaves the device until an account is set up (SYNC-1). Records pulled from the server
are written with the server stamps and are not sent back.

## First sync of a device (merge)

When a device with local data signs in (SYNC-3):

1. Pull the whole account.
2. A local profile with the same name as a server profile becomes that profile: its id is
   replaced by the server id, in all records below it.
3. Within a merged profile, a local playlist with the same server URL and user name becomes
   the server playlist in the same way.
4. Content-based ids are derived again from the new ids.
5. Everything local goes into the outbox with its existing stamps and is pushed. The merge
   rule decides per field, so the newest progress of both sides survives.

Signing out keeps all local data and stops syncing. Signing in again, also to another
account, sends everything local once more.

## Accounts and encryption

- One household account per installation (SYNC-5). Registration mode is a server setting:
  `open`, `invite` (one-time codes created by the operator) or `closed` (SYNC-8).
- The account password never leaves the device. The app derives a master key with Argon2id
  from the password and a random per-account salt (about 19 MiB, two passes, in a background
  isolate), then two keys with HKDF: an authentication key sent to the server at sign-in,
  stored there only as a hash, and an encryption key that the server never sees.
- A random data key encrypts the playlist passwords (AES-256-GCM). The server stores it
  only wrapped with the encryption key. All devices of the household derive the same key from
  the same password and unwrap the data key, so playlists work right after sign-in
  (SYNC-6).
- Changing the password needs the current one and wraps the data key again; nothing else is
  re-encrypted. Signed-in devices stay signed in.
- If the password is forgotten, the operator sets a new one (`reset-password`). This creates
  a new data key and signs out all devices. Profiles, settings and progress stay. A device
  that still has the playlist passwords in its secure storage encrypts them with the new key
  when it signs in again; otherwise they are entered once more on one device.
- Sign-in returns a device token (random, stored only as a hash). Devices are listed and can
  be signed out in the app.

## Server operation

- Native Dart binary in a minimal image (18 MB, about 10 MB of RAM when idle).
- Stateless: several instances can run behind a load balancer on one PostgreSQL database.
  All tables are keyed and indexed by household.
- Configuration through environment variables (database URL, registration mode, port).
  Database migrations run at start. Operation guide: [`server/README.md`](../server/README.md).
- TLS is terminated by a reverse proxy (for example the one built into Synology DSM).
- `docker-compose.yml` with server and PostgreSQL for a NAS; images for amd64 and arm64 on
  the GitHub Container Registry.
