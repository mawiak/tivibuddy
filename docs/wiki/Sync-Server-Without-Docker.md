# Install without Docker

The server is a single native program. Without Docker you need a PostgreSQL database and a way
to keep the program running, for example systemd. The steps below are for Debian and Ubuntu;
other Linux distributions work the same with their own package names.

## 1. PostgreSQL

```sh
sudo apt install postgresql
sudo -u postgres psql -c "CREATE USER tivibuddy WITH PASSWORD 'choose-a-long-password';"
sudo -u postgres psql -c "CREATE DATABASE tivibuddy OWNER tivibuddy;"
```

An existing PostgreSQL 14 or newer works as well. The server creates and migrates its tables
itself.

## 2. The program

Download the archive for your CPU from the
[releases](https://github.com/mawiak/tivibuddy/releases?q=server-v) (`linux-x64` for Intel and
AMD, `linux-arm64` for 64-bit ARM such as a Raspberry Pi 4 or 5 with a 64-bit system):

```sh
VERSION=0.1.0
ARCH=x64   # or arm64
curl -fsSLO https://github.com/mawiak/tivibuddy/releases/download/server-v$VERSION/tivibuddy-server-$VERSION-linux-$ARCH.tar.gz
tar xzf tivibuddy-server-$VERSION-linux-$ARCH.tar.gz
sudo install -D -m 755 tivibuddy-server-$VERSION-linux-$ARCH/tivibuddy-server /opt/tivibuddy-server/tivibuddy-server
```

`SHA256SUMS` in the release lists the checksums of the archives.

## 3. Configuration

```sh
sudo tee /etc/tivibuddy-server.env > /dev/null <<'ENV'
DATABASE_URL=postgres://tivibuddy:choose-a-long-password@localhost:5432/tivibuddy?sslmode=disable
REGISTRATION=invite
PORT=8080
ENV
sudo chmod 600 /etc/tivibuddy-server.env
```

All settings: [Configuration](Sync-Server-Configuration). Special characters in the password
must be URL-encoded in `DATABASE_URL`, or use the `POSTGRES_*` variables instead.

## 4. Run it as a service

```sh
sudo useradd --system --no-create-home --shell /usr/sbin/nologin tivibuddy
sudo tee /etc/systemd/system/tivibuddy-server.service > /dev/null <<'UNIT'
[Unit]
Description=TiviBuddy sync server
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
User=tivibuddy
EnvironmentFile=/etc/tivibuddy-server.env
ExecStart=/opt/tivibuddy-server/tivibuddy-server serve
Restart=on-failure
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now tivibuddy-server
systemctl status tivibuddy-server
curl http://localhost:8080/api/v1/info
```

The log is in `journalctl -u tivibuddy-server`.

## 5. Operator commands

The commands need the same configuration:

```sh
sudo bash -c 'set -a; . /etc/tivibuddy-server.env; /opt/tivibuddy-server/tivibuddy-server invite'
```

See [Operation](Sync-Server-Operation) for all commands.

## Updating

Download the new archive, replace `/opt/tivibuddy-server/tivibuddy-server` and run
`sudo systemctl restart tivibuddy-server`. Database changes are applied on start.

## Other systems (macOS, Windows, 32-bit ARM)

There are no prebuilt programs for these yet. With the [Dart SDK](https://dart.dev/get-dart)
you can build one from the repository:

```sh
git clone https://github.com/mawiak/tivibuddy.git
cd tivibuddy/server
dart pub get
dart compile exe bin/server.dart -o tivibuddy-server
```

On macOS PostgreSQL is available through Homebrew (`brew install postgresql@17`); Docker
Desktop with the [Docker Compose setup](Sync-Server-Docker) is usually simpler.
