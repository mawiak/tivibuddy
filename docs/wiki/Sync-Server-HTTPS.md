# HTTPS and access from outside

Inside the home network the app can talk to the server over plain HTTP
(`http://nas:8080`). When devices connect over the internet, put the server behind a reverse
proxy with HTTPS. Sync data contains profile names and viewing history; playlist passwords are
end-to-end encrypted either way, and the account password never leaves the device.

Set `TRUST_PROXY=true` behind a proxy, so logs and the sign-in rate limit see the real client
addresses.

## Synology DSM

1. Control Panel, **Login Portal**, **Advanced**, **Reverse Proxy**, **Create**.
2. Source: protocol `HTTPS`, host name for example `sync.example.com`, port `443`.
3. Destination: protocol `HTTP`, host name `localhost`, port `8080` (the `PORT` from `.env`).
4. Control Panel, **Security**, **Certificate**: add a Let's Encrypt certificate for the host
   name and assign it to the reverse proxy entry (Settings).
5. Forward port 443 on your router to the NAS, and point the host name to your connection (for
   example with Synology DDNS).

In the app use `https://sync.example.com`.

## Caddy

```
sync.example.com {
    reverse_proxy localhost:8080
}
```

Caddy gets and renews the certificate itself.

## nginx

```nginx
server {
    listen 443 ssl;
    server_name sync.example.com;
    ssl_certificate     /etc/letsencrypt/live/sync.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/sync.example.com/privkey.pem;
    client_max_body_size 16m;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

## Without opening ports

A VPN into the home network (for example WireGuard, Tailscale or the VPN server of your router
or NAS) lets devices use the internal address from anywhere.

## Several instances

The server keeps no state of its own. For many households, run several instances with the
same `DATABASE_URL` behind a load balancer; no sticky sessions are needed.
