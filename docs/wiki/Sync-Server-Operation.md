# Operation: accounts, updates, backups

## Operator commands

The server program has a few commands besides `serve`. With Docker Compose run them as
`docker compose exec server /app/tivibuddy-server <command>`; without Docker see
[Install without Docker](Sync-Server-Without-Docker#5-operator-commands).

| Command                   | Effect                                                                  |
|---------------------------|-------------------------------------------------------------------------|
| `invite [days]`           | Creates a one-time invite code, valid 7 days or the given number of days |
| `accounts`                | Lists the households with their number of devices and records          |
| `reset-password <name>`   | Sets a new password for a household (asked for after the command)      |
| `delete-account <name>`   | Deletes a household with all its data                                   |
| `healthcheck`             | Exit code 0 when the local server answers (used by Docker)             |
| `help`                    | Shows the commands                                                      |

## A forgotten password

`reset-password` sets a new password. Because playlist passwords are encrypted with a key that
only the old password could unlock:

- all devices of the household are signed out and sign in again with the new password,
- profiles, settings and progress stay,
- a device that still knows the playlist passwords encrypts them again when it signs in;
  otherwise they are entered once more on one device.

A household member who knows the current password changes it in the app instead (coming
soon); nothing is lost then.

## Removing a device

A device that was sold or lost: delete the household's sign-in on it by signing out in the
app, or reset the password, which signs out all devices.

## Updates

| Setup          | Update                                                                   |
|----------------|--------------------------------------------------------------------------|
| Docker Compose | `docker compose pull && docker compose up -d`                             |
| Synology       | See [Synology, updating](Sync-Server-Synology#updating)                   |
| Binary         | Replace the program, `sudo systemctl restart tivibuddy-server`            |

Database changes are applied when the new version starts. What changed is in the
[server changelog](https://github.com/mawiak/tivibuddy/blob/develop/server/CHANGELOG.md) and
on the [releases](https://github.com/mawiak/tivibuddy/releases?q=server-v). Apps keep working
during an update; their changes wait on the devices until the server is back.

## Backups

All data is in PostgreSQL. A dump is consistent while the server runs:

```sh
# Docker Compose
docker compose exec -T db pg_dump -U tivibuddy tivibuddy | gzip > tivibuddy-$(date +%F).sql.gz

# without Docker
sudo -u postgres pg_dump tivibuddy | gzip > tivibuddy-$(date +%F).sql.gz
```

Restore into an empty database:

```sh
docker compose stop server
gunzip -c tivibuddy-2026-12-13.sql.gz | docker compose exec -T db psql -U tivibuddy tivibuddy
docker compose start server
```

After a restore, devices download the restored state again. Changes made after the backup
that only a device still has are not sent again by themselves: sign out and in again on that
device (Settings, Sync), which sends everything it has and merges it with the restored data.

Copying the `data` folder works too when the containers are stopped.

## Logs

One line per request with address, method, path, status and duration; no passwords, tokens or
contents:

```sh
docker compose logs -f server
```

## Moving to another machine

Back up on the old machine, set up the new one, restore the dump, and change the server
address in the app (sign out and sign in with the new address).
