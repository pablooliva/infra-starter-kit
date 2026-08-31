# secrets (SOPS + age)

Only **encrypted** files live here. `.gitignore` is deny-all-then-allowlist, so
plaintext cannot be committed by accident.

```sh
sops -e app.env > app.sops.env                  # encrypt
sops app.sops.env                               # edit in place (decrypt→$EDITOR→re-encrypt)
sops -d app.sops.env > /path/to/.env.prod       # decrypt on deploy
```

## Rules

1. **Encrypt the whole env file, not just the "interesting" values.** Partial
   encryption is how a deployment ends up with production credentials sitting
   in plaintext on three laptops while everyone believes secrets are "in SOPS".
2. **One age recipient per person + one per host** (see `../.sops.yaml`). A
   single shared recipient means you cannot revoke an individual.
3. The age **private** key is never in git: host `~/.config/sops/age/keys.txt`
   (chmod 600) + the team password manager.
4. After decrypting on the host: `chmod 600` **and** `chown` to the container's
   uid. A container running `cap_drop: ALL` has no `CAP_DAC_OVERRIDE` and
   cannot read a root-owned env file — it will crash-loop on boot.
5. Rotating a secret = an MR + redeploy. Record which secrets invalidate live
   sessions in `docs/runbooks/secret-rotation.md`.

## The `$$` escaping trap

Docker Compose **interpolates** `env_file` values. A literal `$` in a value
(bcrypt hashes, some generated passwords) gets mangled. Store such values
**pre-escaped** (`$$`) inside the SOPS file so a plain decrypt yields a
compose-ready file. And do not name the decrypted file `.env` — Compose
auto-loads a project `.env` and interpolates it; use `caddy.env`, `.env.prod`,
etc. and pass it explicitly.
