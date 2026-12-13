# TiviBuddy sync server

Installation guides for users (Docker, Synology, without Docker, HTTPS, operation) are in the
[wiki](https://github.com/mawiak/tivibuddy/wiki/Sync-Server). This file is the short version
for developers.

Keeps profiles, playlists, profile settings and viewing progress equal on all devices of a
household. The app works without it; sync is optional. Design: [`docs/sync.md`](../docs/sync.md).

- Native binary in a 18 MB image, about 10 MB of RAM when idle.
- PostgreSQL as the only dependency. Stateless, so several instances can run behind a load
  balancer on one database.
- Images for `linux/amd64` and `linux/arm64` on `ghcr.io/mawiak/tivibuddy-server`: `latest`
  and `X.Y.Z`, released automatically when the server changes; Linux binaries on the GitHub
  releases `server-vX.Y.Z`. Changes: [`CHANGELOG.md`](CHANGELOG.md).

## Quick start with Docker Compose

1. Create a folder and put [`docker-compose.yml`](docker-compose.yml) and
   [`.env.example`](.env.example) into it. Rename `.env.example` to `.env`.
2. In `.env`, set `POSTGRES_PASSWORD` to a long random value.
3. Run `docker compose up -d`.
4. Create an invite code for the first household:
   `docker compose exec server /app/tivibuddy-server invite`
5. In the app: Settings, Sync, enter the server address, a user name, a password and the
   invite code.

The database is stored in `./data` next to the compose file. Back up that folder (or use
`pg_dump`) to keep the accounts.

## Synology NAS

1. Install **Container Manager** from the Package Center.
2. In File Station, create a folder such as `docker/tivibuddy` and upload
   `docker-compose.yml` and `.env` (see above).
3. Container Manager, Project, Create: choose the folder, select "Use existing
   docker-compose.yml" and start the project.
4. For access from outside the home network, use a reverse proxy with HTTPS: Control Panel,
   Login Portal, Advanced, Reverse Proxy. Source `HTTPS`, a host name with a certificate, port
   443; destination `HTTP`, `localhost`, the port from `.env`. Set `TRUST_PROXY=true` in `.env`
   so the logs show the real client addresses.
5. Invite codes: Container Manager, Container, `server`, Terminal, Create, command
   `/app/tivibuddy-server invite`.

Inside the home network the app can use `http://<nas-address>:8080`. Over the internet always
use HTTPS: the sync data contains viewing history and profile names (playlist passwords are
end-to-end encrypted either way).

## Configuration

| Variable            | Default     | Meaning                                                    |
|---------------------|-------------|------------------------------------------------------------|
| `DATABASE_URL`      |             | `postgres://user:password@host:5432/db?sslmode=disable`; replaces the `POSTGRES_*` variables |
| `POSTGRES_HOST`     | `localhost` | Database host                                              |
| `POSTGRES_PORT`     | `5432`      | Database port                                              |
| `POSTGRES_USER`     | `tivibuddy` | Database user                                              |
| `POSTGRES_PASSWORD` |             | Database password                                          |
| `POSTGRES_DB`       | `tivibuddy` | Database name                                              |
| `POSTGRES_SSLMODE`  | `disable`   | `disable`, `require`, `verify-full`                        |
| `PORT`              | `8080`      | HTTP port                                                  |
| `REGISTRATION`      | `invite`    | `open` (anyone), `invite` (one-time codes) or `closed`     |
| `TRUST_PROXY`       | `false`     | Take the client address from `X-Forwarded-For`             |

The database schema is created and migrated when the server starts.

## Operator commands

Run them with `docker compose exec server /app/tivibuddy-server <command>`.

| Command                   | Effect                                                         |
|---------------------------|----------------------------------------------------------------|
| `invite [days]`           | One-time invite code, valid 7 days by default                  |
| `accounts`                | Households with their number of devices and records            |
| `reset-password <user>`   | New password for a household (asked for after the command). All devices are signed out. Profiles and progress stay; a device that still knows the playlist passwords encrypts them again when it signs in |
| `delete-account <user>`   | Deletes a household with all its data                          |

## Scaling

Every instance is stateless. Run as many as needed behind a load balancer, all with the same
database. Change numbers are taken under a row lock of the household, so concurrent requests
of one household are ordered and requests of different households do not wait for each other.
Sign-in failures lock an account in the database, which covers all instances; the per-address
rate limit of the sign-in endpoints is kept per instance.

## Development

```sh
cd server
dart pub get
docker run -d --rm --name tivibuddy-test-pg -e POSTGRES_PASSWORD=test \
  -e POSTGRES_DB=tivibuddy_test -p 55432:5432 postgres:17-alpine
TEST_DATABASE_URL='postgres://postgres:test@localhost:55432/tivibuddy_test?sslmode=disable' \
  dart test
DATABASE_URL='postgres://postgres:test@localhost:55432/tivibuddy_test?sslmode=disable' \
  REGISTRATION=open dart run bin/server.dart
```

Without `TEST_DATABASE_URL` the database tests are skipped. Build the image from the
repository root: `docker build -f server/Dockerfile -t tivibuddy-server .`
