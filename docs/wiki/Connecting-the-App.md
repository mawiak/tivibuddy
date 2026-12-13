# Connecting the app

Sync is set up per device in the app; all devices of a household use the same account.

## First device

1. Settings, This device, **Sync**.
2. **Server address**: the address of your sync server, for example `http://nas:8080` or
   `https://sync.example.com`. Not the address of your IPTV provider: that belongs in a
   playlist.
3. **Account name**: 3 to 64 characters (letters, digits, `.`, `_`, `@`, `-`); case does not
   matter.
4. **Password**: at least 8 characters. Keep it safe: it is the key to the synced playlist
   passwords.
5. **Invite code**: when the server asks for one (default), the code from the operator.
6. **Create account**.

The profiles, playlists, settings and progress of the device are uploaded.

## More devices

On a new installation the welcome screen offers **Connect to a sync server**. On a device in
use: Settings, Sync, **Sign in** with the same account name and password.

A device that already has data is merged with the account: a profile with the same name and,
below it, a playlist with the same server and user name become one; for progress and settings
the newer change wins.

## When devices sync

- on start and when the app comes back to the foreground,
- shortly after a change, and every 30 seconds of playback,
- when a player closes or the app goes to the background,
- when a movie or series page opens (fetches the newest position first),
- every five minutes, and as soon as the network is back after a failure.

The Sync entry in the settings shows the state, for example "Synced 14:32" or "Server not
reachable – changes are waiting". **Sync now** on the sync screen starts a sync by hand.

## Signing out

Settings, Sync, **Sign out**. The data stays on the device; it is no longer synced.
