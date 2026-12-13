# Install on a Synology NAS

Needs DSM 7.2 or newer with **Container Manager** and a NAS with an x86-64 or 64-bit ARM CPU
(most models from 2018 on; look up your model's CPU if unsure).

## 1. Install Container Manager

Package Center, search for **Container Manager**, install.

## 2. Prepare a folder

1. In File Station, create the folder `docker/tivibuddy` (the shared folder `docker` is created
   by Container Manager).
2. Download these two files to your computer:
   - [docker-compose.yml](https://raw.githubusercontent.com/mawiak/tivibuddy/develop/server/docker-compose.yml)
   - [.env.example](https://raw.githubusercontent.com/mawiak/tivibuddy/develop/server/.env.example)
3. Open `.env.example` in a text editor, set `POSTGRES_PASSWORD` to a long random value and
   save it as `.env` (with the leading dot). If your computer hides or refuses the name, save
   it as `env.txt`, upload it and rename it to `.env` in File Station.
4. Upload `docker-compose.yml` and `.env` into `docker/tivibuddy`.

## 3. Create the project

1. Container Manager, **Project**, **Create**.
2. Project name `tivibuddy`, path `docker/tivibuddy`.
3. Source: **Use existing docker-compose.yml**.
4. Skip the web portal settings and finish. Container Manager downloads the images and starts
   the project.

Under **Container** you should see `tivibuddy-server-1` and `tivibuddy-db-1` running. The
database files are in `docker/tivibuddy/data`.

## 4. Check it

Open `http://<nas-address>:8080/api/v1/info` in a browser. It shows the version and the
registration mode.

If port 8080 is used by something else on the NAS, set another `PORT` in `.env` and rebuild
the project (Project, `tivibuddy`, Action, Build).

## 5. Create an invite code

A new server without households prints a code for the first one in its log: Container,
`tivibuddy-server-1`, Details, **Log**. For more codes:

1. Container Manager, **Container**, select `tivibuddy-server-1`, **Action**, **Open terminal**
   (or Details, Terminal).
2. **Create**, choose **Launch with command**, enter `/app/tivibuddy-server invite`.
3. The terminal shows the code, for example `K7QD-M2XP-9HRA`.

With SSH enabled you can also run
`sudo docker exec tivibuddy-server-1 /app/tivibuddy-server invite`.

## 6. Connect the app

Settings, Sync in the app: server address `http://<nas-address>:8080`, account name, password,
invite code, **Create account**. See [Connecting the app](Connecting-the-App).

## Access from outside the home network

Use the reverse proxy of DSM with a certificate, see
[HTTPS and access from outside](Sync-Server-HTTPS#synology-dsm).

## Updating

The reliable way is SSH (Control Panel, Terminal & SNMP, enable SSH):

```sh
cd /volume1/docker/tivibuddy
sudo docker compose pull
sudo docker compose up -d
```

In the Container Manager interface: stop the project, update the image
`ghcr.io/mawiak/tivibuddy-server` under **Image** when an update is offered, and start the
project again. To stay on a version, set `TIVIBUDDY_VERSION` in `.env` (for example `0.1`).

## Backups

Include `docker/tivibuddy` in Hyper Backup. For a consistent copy while the server runs, see
[Operation](Sync-Server-Operation#backups).
