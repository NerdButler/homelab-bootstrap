# Home Lab Bootstrap — Recovery Runbook

This repo holds **Tier 0** of the home lab: Gitea, its Postgres DB, and Dockhand.
Everything else (Tier 1+) lives in the `docker-stacks` repo **inside Gitea** and is
deployed by Dockhand. Tier 0 is the layer Gitea itself runs on, so it is governed by
one rule:

> **Tier 0 must never depend on Gitea being up.**
> Its source of truth lives off-Gitea, and it is deployed by hand — never by
> Dockhand pulling from Gitea. Otherwise a Gitea outage becomes unrecoverable.

Keep a readable copy of this runbook somewhere that survives Gitea being down
(external git host, and/or a printed/offline note). A runbook stored only in the
system you're recovering is no runbook at all.

---

## Architecture (tiers)

| Tier | Contents | Source of truth | Deployed by |
|------|----------|-----------------|-------------|
| 0 (this repo) | Gitea, Postgres, Dockhand | **External mirror** (not Gitea) | Hand: `./bootstrap.sh` |
| 1+ | `docker-stacks` (fwdesk/*, other stacks) | Gitea | Dockhand |

Host: **nerdserve**. Data volumes live under `/home/nerdbutler/dockerfiles/infrastructure/`:
- `gitea/`      — Gitea data: repos, config, LFS, wikis
- `postgres14/` — Postgres data directory
- `dockhand/`   — Dockhand app data

---

## One-time setup

### 1. Establish an off-Gitea source of truth (breaks the circular dependency)
Pick ONE:

- **Push-mirror to an external host (recommended).** Create a private repo on an
  external host (e.g. GitHub), then in Gitea:
  `Repo > Settings > Mirror Settings > Push Mirror` → add the external URL + a token.
  Every push to Gitea then replicates off-box automatically.
- **Periodic git bundle to backup storage.** If you don't want a second git host:
  ```
  git bundle create /path/to/backup/homelab-bootstrap.bundle --all
  ```
  A bundle is a single-file, clonable repo. Ship it off-box on a schedule.

> The `.env` is gitignored and is **not** carried by git/mirror. Back it up
> separately (see below) — without it the stack won't start.

### 2. Place secrets on the host
```
cp .env.example .env      # then edit real values, OR restore .env from backup
```
Keep `.env` next to `compose.yml` on nerdserve. Include it in your off-box backups.

### 3. Schedule backups
Run `backup.sh` on a cron (see that script's header). It produces a full `gitea dump`
(DB + repos + config + LFS). Ship the output and the `.env` off-box.

---

## Disaster recovery (bare machine, Gitea gone)

1. **Get this repo onto the host — from the external mirror, NOT Gitea:**
   ```
   git clone <external-mirror-url> homelab-bootstrap
   cd homelab-bootstrap
   ```
   (Or `git clone homelab-bootstrap.bundle homelab-bootstrap`.)

2. **Restore secrets:** put the backed-up `.env` next to `compose.yml`.

3. **Restore data volumes** from backup into
   `/home/nerdbutler/dockerfiles/infrastructure/{gitea,postgres14,dockhand}`.
   - If restoring from a `gitea dump` archive, follow Gitea's restore procedure
     (unpack DB dump → `psql` import; unpack `data/`, `repos/`, `conf/` into the
     gitea volume). See https://docs.gitea.com/administration/backup-and-restore
   - If restoring from raw volume copies, restore the directories as-is.

4. **Bring up Tier 0 by hand:**
   ```
   ./bootstrap.sh
   ```
   Verify Gitea at `http://<host>:3001` and Dockhand at `http://<host>:3009`.

5. **Re-establish the push mirror** (step 1 above) if the external host changed.

6. **Tier 1+ recovers itself:** with Gitea back, Dockhand redeploys the
   `docker-stacks` stacks from Gitea as normal.

---

## Notes / gotchas

- **DB password is in git history.** `POSTGRES_PASSWORD` was previously committed in
  plaintext, so treat it as compromised. To rotate on the *running* stack (changing
  `.env` alone won't rotate an already-initialized Postgres volume):
  ```
  docker exec -it db psql -U gitea -c "ALTER USER gitea WITH PASSWORD 'NEW_PASS';"
  ```
  then update `POSTGRES_PASSWORD` in `.env`, update Gitea's DB password (it reads
  `GITEA__database__PASSWD` from the same var), and `docker compose up -d`.
- **`depends_on` only waits for container start, not DB readiness.** `restart: always`
  masks this (Gitea crash-loops until Postgres accepts connections). Optional
  hardening: add a Postgres healthcheck + `depends_on: { db: { condition:
  service_healthy } }`.
