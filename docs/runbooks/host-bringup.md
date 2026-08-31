# Runbook — new host bring-up

1. Provision the VM (Ubuntu LTS). Point DNS at it — Caddy issues TLS as soon as
   the name resolves.
2. `cp ansible/inventory.example.ini ansible/inventory.ini`, set the host.
3. Fill `admin_users` and `service_users` in
   `ansible/roles/hardening/defaults/main.yml`.
   ⚠️ Do not give a human uid 1000 if your containers run as 1000.
4. `ansible-playbook -i ansible/inventory.ini ansible/site.yml --check` first.
   On an existing host, run role-by-role.
5. Apply for real. **Keep your current SSH session open** and open a *second*
   session to verify before closing the first — an sshd drop-in that locks you
   out is only recoverable via console.
6. Verify:
   ```sh
   ssh admin@host true                      # key login works
   ssh -o PreferredAuthentications=password admin@host   # must be refused
   sudo ufw status verbose                  # 22/80/443, default deny incoming
   sudo docker info | grep -i 'no-new-privileges\|live-restore'
   getent group docker                      # must be EMPTY
   timedatectl status                       # NTP synchronised
   ```
7. Attach the cloud-provider firewall (the real backstop — Docker can bypass ufw).
8. `docker network create caddy_net`
9. Put the age private key at `~/.config/sops/age/keys.txt` (chmod 600).
10. Decrypt secrets, `chmod 600`, `chown` to the container uid.
11. **Chown every bind-mount to the pinned container uid before the first `up`.**
    `cap_drop: ALL` removes `CAP_DAC_OVERRIDE`; a root-owned path means an
    EACCES crash-loop on boot:
    ```sh
    sudo chown -R 1000:1000 data/app data/node-exporter-textfile .env.prod
    sudo chown -R 999:999   data/postgres
    ```
12. `cd edge && docker compose up -d`, then `./prod.sh up -d`, then
    `./prod-mon.sh up -d`.
13. `crontab backups/crontab.example`
14. Run the post-deploy verification in `../CHECKLIST.md`.
