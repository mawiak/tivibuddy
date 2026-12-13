# Sync server

The sync server is a small service that the TiviBuddy apps of one household talk to. It is
not your IPTV provider: the address of the provider goes into a playlist in the app; the sync
server only stores your TiviBuddy data.

## What it synchronizes

- Profiles (name, picture, PIN)
- Playlists, including their passwords, which are encrypted on the device before they are sent
  (end-to-end: the server cannot read them)
- Profile settings such as the language
- Progress, watched state and favorites of movies, series and episodes

Device settings such as the decoder or the frame rate matching stay on each device. Channel
lists, the guide and the movie catalog come from your provider and are not synchronized.

Devices work offline. Changes made without a connection are sent later; when the same thing
was changed on two devices, the change made last wins, field by field.

## What it needs

| Item       | Requirement                                                          |
|------------|----------------------------------------------------------------------|
| CPU        | x86-64 (amd64) or 64-bit ARM (arm64)                                 |
| Memory     | About 10 MB for the server, plus PostgreSQL (about 50 to 100 MB)    |
| Disk       | A few MB per household                                               |
| Database   | PostgreSQL 14 or newer (included in the Docker Compose setup)        |
| Network    | One TCP port (8080 by default) reachable from your devices           |

32-bit ARM devices (for example older budget NAS models with an ARMv7 CPU) are not supported
yet.

## Ways to install

| Method                                           | Good for                                  |
|--------------------------------------------------|-------------------------------------------|
| [Docker Compose](Sync-Server-Docker)             | Any Linux machine or NAS with Docker      |
| [Synology Container Manager](Sync-Server-Synology) | Synology NAS with DSM 7.2 or newer      |
| [Portainer stack](Sync-Server-Portainer)          | Any Docker host managed with Portainer   |
| [Binary without Docker](Sync-Server-Without-Docker) | Linux servers with an existing PostgreSQL |

## Versions

The server has its own version number, independent of the app. Every release is published as

- the Docker image `ghcr.io/mawiak/tivibuddy-server`, tags `X.Y.Z`, `X.Y` and `latest`
- a GitHub release `server-vX.Y.Z` with Linux binaries and the changelog

Any app version works with any server version that speaks the same API (`/api/v1`). The
server stores data generically, so an older server keeps working with a newer app.

## Security in short

- The account password never leaves the device; the server receives a key derived from it and
  stores only a hash of that key.
- Playlist passwords are end-to-end encrypted.
- Use HTTPS when the server is reachable from the internet, see
  [HTTPS and access from outside](Sync-Server-HTTPS). Inside the home network plain HTTP works.
- New accounts can be open to everyone, limited to invite codes (default) or closed.
