# Configuration

The server is configured with environment variables. In the Docker Compose setup they are set
in `.env`; without Docker in `/etc/tivibuddy-server.env` or the environment of the service.

## Server

| Variable       | Default  | Meaning                                                             |
|----------------|----------|---------------------------------------------------------------------|
| `PORT`         | `8080`   | HTTP port of the server                                             |
| `REGISTRATION` | `invite` | Who may create accounts, see below                                  |
| `TRUST_PROXY`  | `false`  | `true` behind a reverse proxy: client addresses are taken from `X-Forwarded-For` for the logs and the sign-in rate limit |

## Database

Either one URL:

| Variable       | Example                                                          |
|----------------|------------------------------------------------------------------|
| `DATABASE_URL` | `postgres://tivibuddy:secret@db.example:5432/tivibuddy?sslmode=require` |

or the parts:

| Variable            | Default     |
|---------------------|-------------|
| `POSTGRES_HOST`     | `localhost` |
| `POSTGRES_PORT`     | `5432`      |
| `POSTGRES_USER`     | `tivibuddy` |
| `POSTGRES_PASSWORD` | (required)  |
| `POSTGRES_DB`       | `tivibuddy` |
| `POSTGRES_SSLMODE`  | `disable`   |

`sslmode` is `disable`, `require` or `verify-full`; use TLS when the database is on another
machine.

## Docker Compose only

| Variable            | Default  | Meaning                                                   |
|---------------------|----------|-----------------------------------------------------------|
| `TIVIBUDDY_VERSION` | `latest` | Image tag: `latest`, a release such as `0.1.0`, or `0.1` for the newest bug fix of 0.1 |

## Registration modes

| `REGISTRATION` | New accounts                                                        |
|----------------|---------------------------------------------------------------------|
| `invite`       | Only with a one-time code from the operator (`invite` command)      |
| `open`         | Anyone who reaches the server can create an account                 |
| `closed`       | None; existing accounts keep working                                |

`invite` suits a home server and providers that hand out codes; use `open` only in a trusted
network.

## Fixed values

- Sign-in: after five wrong passwords an account is locked for 1 minute, doubling with every
  further failure up to 60 minutes. Sign-in requests are limited to 30 per minute and address.
- Requests are at most 16 MB; one sync batch holds at most 500 records.
- Device clocks more than five minutes ahead are corrected by the server.
