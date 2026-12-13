# Troubleshooting

## "The server cannot be reached"

- Open `http://<address>:<port>/api/v1/info` in a browser on the same network. No answer: the
  server is not running or the port is blocked.
- Use the address of the machine, not `localhost`, on TVs and phones (`localhost` is the
  device itself).
- Firewalls: allow the port on the NAS or server (Synology: Control Panel, Security,
  Firewall). Docker Desktop on a Mac needs incoming connections allowed in the macOS firewall.
- `docker compose ps` shows whether both containers are running and healthy;
  `docker compose logs server` shows why the server stopped, for example a wrong
  `POSTGRES_PASSWORD`.

## "No TiviBuddy sync server answers at this address"

Something else answers on that port, for example the NAS web interface. Check the port and the
path; the address is the base of the server without `/api/v1`.

## "Wrong account name or password" / "Too many failed attempts"

After five wrong passwords the account is locked for a while (1 minute, doubling up to 60).
The operator can set a new password with `reset-password`, see
[Operation](Sync-Server-Operation#a-forgotten-password).

## "The server asks for an invite code" / "The invite code is wrong, used or expired"

Create a new code with the `invite` command. Each code works once.

## "Signed out – please sign in again"

The device was removed or the household password was reset. Sign in again on the sync screen;
the data on the device is kept and merged.

## A change does not show on another device

Devices sync on start, when they come back to the foreground and every five minutes. Open the
movie or series page again, or use **Sync now**. The Sync entry in the settings of both devices
shows when they synced last.

## Reporting a problem

Settings, **Send log** includes the sync messages (`sync ok`, `sync offline`, `sync refused`).
On the server, `docker compose logs server` lists every request.
