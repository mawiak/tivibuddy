# Install with Portainer

Portainer deploys the sync server as a stack. This works on any Docker host with Portainer,
for example a Synology NAS.

## 1. Create a folder for the database

The database needs a folder on the host. On a Synology NAS create it in File Station, for
example `docker/tivibuddy/data`; its full path is then `/volume1/docker/tivibuddy/data`.

Use a full host path: a relative path such as `./data` in a stack from the web editor ends up
inside the Portainer container, not on your disk.

The containers are named `tivibuddy-server` and `tivibuddy-db`, so they are easy to tell
apart from other PostgreSQL containers. Inside the stack the database is reached as `db`; that
name is private to the stack and does not clash with services of other stacks.

To use a PostgreSQL you already run instead, remove the `db` service and `depends_on`, create
a user and database `tivibuddy` there, and set
`DATABASE_URL=postgres://tivibuddy:<password>@<host>:5432/tivibuddy?sslmode=disable` in the
server's environment instead of the `POSTGRES_*` variables. The server must reach that host:
put both on a shared Docker network or use the host address.

## 2. Add the stack

Portainer, your environment, **Stacks**, **Add stack**, name `tivibuddy`, **Web editor**, and
paste:

```yaml
services:
  server:
    container_name: tivibuddy-server
    image: ghcr.io/mawiak/tivibuddy-server:${TIVIBUDDY_VERSION:-latest}
    restart: unless-stopped
    depends_on:
      db:
        condition: service_healthy
    environment:
      POSTGRES_HOST: db
      POSTGRES_USER: tivibuddy
      POSTGRES_DB: tivibuddy
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD}
      REGISTRATION: ${REGISTRATION:-invite}
      TRUST_PROXY: ${TRUST_PROXY:-false}
    ports:
      - "${PORT:-8080}:8080"

  db:
    # A fixed name tells it apart from other PostgreSQL containers.
    container_name: tivibuddy-db
    image: postgres:17-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: tivibuddy
      POSTGRES_DB: tivibuddy
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD}
    volumes:
      - ${DATA_DIR:?set DATA_DIR}:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U tivibuddy -d tivibuddy"]
      interval: 10s
      timeout: 5s
      retries: 10
```

## 3. Environment variables

Below the editor, under **Environment variables**, add (or use **Advanced mode** and paste):

```ini
POSTGRES_PASSWORD=a-long-random-value
DATA_DIR=/volume1/docker/tivibuddy/data
REGISTRATION=invite
PORT=8080
TIVIBUDDY_VERSION=latest
```

Choose a free `PORT` on the host; many NAS systems already use 8080. All settings are
explained on [Configuration](Sync-Server-Configuration).

**Deploy the stack.**

## 4. The first invite code

Open **Containers**, `tivibuddy-server`, **Logs**. A new server
without households prints a code for the first one:

```
TiviBuddy sync server 0.2.0 on port 8080, registration invite
No household yet. Invite code for the first one (valid 7 days): K7QD-M2XP-9HRA
```

Every start without a household prints a new code. Further codes: see
[Operation](Sync-Server-Operation#operator-commands); the image has no shell, so the Portainer
console cannot run them, use `docker exec tivibuddy-server /app/tivibuddy-server invite`
over SSH instead. For a home server it is also fine to set `REGISTRATION=open`, create the
household in the app and then set `REGISTRATION=closed` (stack, **Update the stack**).

## 5. Check and connect

`http://<host>:<PORT>/api/v1/info` in a browser shows the version. In the app: Settings, Sync,
server address `http://<host>:<PORT>`, account name, password, invite code, **Create account**.
See [Connecting the app](Connecting-the-App).

## Updating

Stacks, `tivibuddy`, **Update the stack** with **Re-pull image and redeploy** switched on.
Database changes of a new version are applied when it starts. To stay on a version, set
`TIVIBUDDY_VERSION` to it (for example `0.2`).
