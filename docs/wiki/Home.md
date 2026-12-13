# TiviBuddy

TiviBuddy is an open source IPTV player for Fire TV, Android TV, phones, tablets, iOS, macOS,
Windows and Linux. It plays Xtream Codes playlists with a TV guide, movies and series, and is
operated with a remote like other TV players.

## Sync server

The optional TiviBuddy sync server keeps profiles, playlists, settings and the progress of
movies and series equal on all devices of a household. You run it yourself, for example on a
NAS. The app works fully without it.

- [Sync server overview](Sync-Server)
- [Install with Docker Compose](Sync-Server-Docker)
- [Install on a Synology NAS](Sync-Server-Synology)
- [Install with Portainer](Sync-Server-Portainer)
- [Install without Docker](Sync-Server-Without-Docker)
- [Configuration](Sync-Server-Configuration)
- [HTTPS and access from outside](Sync-Server-HTTPS)
- [Operation: accounts, updates, backups](Sync-Server-Operation)
- [Connecting the app](Connecting-the-App)
- [Troubleshooting](Sync-Server-Troubleshooting)

## For developers

The repository is the source of truth: design documents are in `docs/`, the server code in
`server/`, its changes in `server/CHANGELOG.md`. These wiki pages are generated from
`docs/wiki/` in the repository; change them there.
