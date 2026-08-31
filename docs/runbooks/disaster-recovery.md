# Runbook — disaster recovery (host loss)

**RTO target:** ____ h   **RPO target:** ____ h   **Last drill:** ______ (took ___)

Fill those in. Until the drill, RTO is a guess.

1. Provision a new host; point DNS at it.
2. `ansible-playbook ... site.yml` → hardened host + Docker + firewall.
3. Restore the age key from the password manager; decrypt secrets.
4. `docker network create caddy_net`; restore the `caddy_data` volume from the
   config backup **before** starting Caddy — otherwise every cert re-issues and
   you may hit Let's Encrypt rate limits (5/domain/week) mid-incident.
5. Bring up the edge, then restore data **before** the app takes traffic.
6. Start the app, then monitoring.
7. Reinstall cron.
8. Verify: login end-to-end, a write reaches the DB, TLS valid, alerts firing
   (trigger one deliberately), first backup completes.

## Restore commands
```sh
# Postgres
docker exec -i app-postgres pg_restore --username "$PGUSER" --dbname "$PGDB" \
  --clean --if-exists < /restore/app_<stamp>.dump

# Config
tar -xzf config_<stamp>.tar.gz -C /opt/docker/app

# Caddy ACME state
docker run --rm -v edge_caddy_data:/data -v "$PWD":/backup alpine \
  tar -xzf /backup/caddy_data_<stamp>.tar.gz -C /data
```

## Drill
Quarterly, restore into a scratch host and time it. Record the number above.
