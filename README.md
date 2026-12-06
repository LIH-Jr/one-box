# One-Box Server

**A fresh Ubuntu VPS → a hardened, self-healing app server, with one command.** Ansible sets up the box, Docker Compose runs the stack, Caddy handles HTTPS, and every deploy is blue-green with zero downtime.

Built for the small-team reality: one $5 server, done properly.

```mermaid
flowchart LR
  U[Users] -->|HTTPS| C[Caddy<br/>auto TLS]
  C -->|live| B[app-blue]
  C -.->|next deploy| G[app-green]
  C --> K[status.domain<br/>Uptime Kuma]
  GH[GitHub Actions] -->|image| R[(GHCR)]
  GH -->|ssh deploy.sh| C
  S[(S3 bucket)] <-->|restic, daily| D[/opt/one-box + volumes/]
```

## Proven, not promised

| Claim | Proof |
|---|---|
| **Zero-downtime deploys** | CI deploys v1 → v2 while sending ~10 requests/s. Any failed request fails the build. Locally: **211 requests, 0 failed** |
| **Bad builds never go live** | The new slot must pass its healthcheck before Caddy switches. A broken image is stopped and the old one keeps serving |
| **Playbook is idempotent** | CI runs it twice on a fresh Ubuntu 24.04. The second run must report `changed=0` |
| **Small, clean image** | Static Go binary on `scratch`: **~10 MB**, no shell, runs as non-root. Trivy scans every build |
| **Backups restore** | `restore-test.sh` restores the latest snapshot and checks the files came back |

## What the playbook does

| Role | What |
|---|---|
| `base` | Updates, base tools, timezone, **automatic security updates**, swap file |
| `users` | `deploy` user with SSH keys and sudo |
| `ssh` | **Keys only**, no root login, no passwords, `AllowUsers deploy`. Config validated with `sshd -t` before restart |
| `firewall` | ufw: deny all incoming except SSH, 80 and 443 |
| `fail2ban` | 5 failed SSH logins in 10 min → banned for 1 hour |
| `docker` | Docker Engine + Compose from Docker's repo, **log rotation** so the disk never fills |
| `backups` | restic to any S3 bucket, daily systemd timer, keeps 7 daily + 4 weekly, checks 5% of data each run |
| `stack` | Copies the stack to `/opt/one-box` and starts it |

## The stack

- **Caddy** in front: automatic HTTPS, HTTP/3, security headers, `Server` header removed.
- **Two app slots**, `app-blue` and `app-green`: read-only filesystem, `no-new-privileges`, healthchecks.
- **Uptime Kuma** at `status.<domain>` for uptime checks and alerts.

## Deploys

```bash
./deploy.sh ghcr.io/you/app:abc1234
# → live: blue · deploying to green
# ✓ traffic → green
# ✓ done · blue stopped
```

1. Start the new image in the idle slot.
2. Wait for its healthcheck (up to 60s). If it fails: stop it, keep the old one live, exit 1.
3. Point Caddy at the new slot (`caddy reload`, no dropped connections).
4. Stop the old slot after in-flight requests finish.

**Rollback** = deploy the previous image tag.

## Use it

```bash
# 1. Your server and key
cp ansible/inventory.example.ini ansible/inventory.ini   # set the IP
cp ~/.ssh/id_ed25519.pub keys/authorized_keys

# 2. Set domain, email and image in ansible/group_vars/all.yml, point DNS at the server

# 3. Run it
cd ansible
ansible-galaxy collection install -r requirements.yml
ansible-playbook site.yml
```

After the first run, root login is off: change `ansible_user=root` to `ansible_user=deploy` in your inventory.

**Backups:** set `backups_enabled: true` and export `RESTIC_PASSWORD`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` before running.

**CI deploys:** add `DEPLOY_SSH_KEY` and `DEPLOY_KNOWN_HOSTS` secrets, `DEPLOY_HOST` and `DEPLOY_ENABLED=true` variables.

## CI

| Workflow | Runs |
|---|---|
| [`ci.yml`](.github/workflows/ci.yml) | yamllint, ansible-lint (production profile), shellcheck, Go tests, image build + Trivy, **zero-downtime test** |
| [`playbook.yml`](.github/workflows/playbook.yml) | Playbook on fresh Ubuntu 24.04, twice, then checks firewall, fail2ban and the deploy user |
| [`deploy.yml`](.github/workflows/deploy.yml) | Image to GHCR, then blue-green deploy over SSH (opt-in) |

## Author

**Tambu Lih Junior (Xarckeys)**, lead mobile developer. More at [tambulih.dev](https://tambulih.dev).

## License

MIT
