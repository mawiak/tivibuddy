# Install with Docker Compose

This runs the sync server and its PostgreSQL database as two containers. It works on any
Linux machine or NAS with Docker and the Compose plugin (`docker compose version`).

For a Synology NAS see [Install on a Synology NAS](Sync-Server-Synology).

## 1. Create a folder with the two files

```sh
mkdir tivibuddy-server && cd tivibuddy-server
curl -fsSLO https://raw.githubusercontent.com/mawiak/tivibuddy/develop/server/docker-compose.yml
curl -fsSL -o .env https://raw.githubusercontent.com/mawiak/tivibuddy/develop/server/.env.example
```

The two files are also included in every release archive.

## 2. Set a database password

Open `.env` and replace `change-me` with a long random value, for example the output of
`openssl rand -hex 24`:

```ini
POSTGRES_PASSWORD=3f9c0d6e1b...
REGISTRATION=invite
PORT=8080
TRUST_PROXY=false
TIVIBUDDY_VERSION=latest
```

All settings are explained on [Configuration](Sync-Server-Configuration).

## 3. Start

```sh
docker compose up -d
docker compose ps
```

Both containers should be `healthy` after a few seconds. Check the server:

```sh
curl http://localhost:8080/api/v1/info
```

It answers with its version and registration mode, for example
`{"version":"0.1.0","registration":"invite","serverTime":...}`.

## 4. Create an invite code

With the default `REGISTRATION=invite`, every new household needs a one-time code:

```sh
docker compose exec server /app/tivibuddy-server invite
```

It prints a code like `K7QD-M2XP-9HRA`, valid for seven days (`invite 30` for 30 days).
A new server without households also prints a code for the first one in its log
(`docker compose logs server`).

## 5. Connect the first device

In the app: Settings, Sync, enter `http://<address-of-the-machine>:8080`, an account name, a
password and the invite code, then **Create account**. Details on
[Connecting the app](Connecting-the-App).

## Where the data is

The database lives in the `data` folder next to `docker-compose.yml`. Back it up as described
in [Operation](Sync-Server-Operation#backups).

## Updating

```sh
docker compose pull
docker compose up -d
```

Database changes of a new version are applied automatically when it starts. To stay on a
version, set `TIVIBUDDY_VERSION=0.1.0` (or `0.1` for its bug fixes) in `.env`.
