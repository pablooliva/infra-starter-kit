# Runbook — service restart

```sh
./prod.sh ps                  # what is running / health status
./prod.sh logs -f app --tail 200
./prod.sh restart app         # single service
./prod-mon.sh restart grafana # monitoring is a SEPARATE project
```

## Edge (Caddy) — never restart casually
```sh
docker exec caddy caddy validate --config /etc/caddy/Caddyfile
docker exec caddy caddy reload   --config /etc/caddy/Caddyfile
```
A `down` risks the ACME state in `caddy_data`. Reload is zero-downtime.

## After config changes
| Changed | Action |
|---|---|
| `Caddyfile` | `caddy validate` + `caddy reload` |
| `prometheus/*.yml` | `curl -X POST http://127.0.0.1:9090/-/reload` |
| Grafana dashboards | Picked up within 30s (provider `updateIntervalSeconds`) |
| Grafana provider *paths* | Restart Grafana |
| `.env.prod` | `./prod.sh up -d` (recreate — restart alone does not re-read env) |
| `daemon.json` | `systemctl reload docker` then restart |

## If a service crash-loops right after a hardening change
Almost always file ownership. `cap_drop: ALL` removed `CAP_DAC_OVERRIDE`, so
the container can only touch files it owns:
```sh
./prod.sh logs app | grep -i 'EACCES\|permission denied'
docker inspect app -f '{{.Config.User}}'    # confirm the pinned uid
sudo chown -R 1000:1000 <the bind-mounted path>
```
