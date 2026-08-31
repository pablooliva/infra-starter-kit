# edge — Caddy reverse proxy

The single HTTPS edge for every app on the host. Automatic Let's Encrypt certs
per site address. **Caddy is the only thing on :80/:443**; every app container
stays on the Docker network or binds `127.0.0.1`.

## Layout
| Path | Purpose |
|---|---|
| `Caddyfile` | Authoritative routing + security headers. No secrets inlined. |
| `sites/` | Per-host extra site blocks, imported only when `EDGE_EXTRA_SITES` points at one. `none.caddy` is the default no-op. |
| `caddy.env` | Gitignored; produced from `../secrets/edge.sops.env`. See `caddy.env.example`. |

## First-time setup
```sh
docker network create caddy_net          # once per host; app stacks join it
sops -d --input-type dotenv --output-type dotenv ../secrets/edge.sops.env > caddy.env
chmod 600 caddy.env
docker compose up -d
```

## After any Caddyfile edit
```sh
docker exec caddy caddy validate --config /etc/caddy/Caddyfile
docker exec caddy caddy reload   --config /etc/caddy/Caddyfile
```

## Rules that bite if ignored
- **Never delete `caddy_data`.** It holds the ACME account and issued certs.
  Let's Encrypt rate-limits to 5 certs per domain per week. Migrating hosts?
  Copy the volume, don't re-issue.
- **Apps must share `caddy_net`** so Caddy can resolve them by container name.
- **`caddy.env`, not `.env`** — Compose auto-loads and interpolates a project
  `.env`, mangling `$` in bcrypt hashes.
- **Set the app's trusted-proxy hop count to 1.** Wrong value silently breaks
  rate limiting and secure-cookie detection at the same time.
