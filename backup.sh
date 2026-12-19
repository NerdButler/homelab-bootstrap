#!/usr/bin/env bash
# Full backup of the Gitea instance (DB + repos + config + LFS) via `gitea dump`.
#
# Cron-ready. Ship BACKUP_DIR off-box (NAS / object storage) — a backup that lives
# only on nerdserve does not survive nerdserve dying. Also back up the `.env`
# separately; it is gitignored and NOT included here.
#
# Example cron (daily at 02:30):
#   30 2 * * *  /home/nerdbutler/Projects/Repos/personal/homelab-bootstrap/backup.sh >> /var/log/gitea-backup.log 2>&1
set -euo pipefail

# --- config -----------------------------------------------------------------
BACKUP_DIR="/mnt/backup/gitea"   # <-- point this at your off-box mount
CONTAINER="gitea"                # gitea container name (see compose.yml)
GITEA_USER="git"                 # user inside the container that owns gitea
KEEP=14                          # how many dated dumps to retain
# ----------------------------------------------------------------------------

STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP_DIR"

echo "[$(date)] Starting gitea dump..."

# `gitea dump` writes an archive to its CWD; run it in /tmp inside the container,
# then copy the result out to the host backup dir.
docker exec -u "$GITEA_USER" -w /tmp "$CONTAINER" \
  gitea dump -t /tmp --file "gitea-dump-${STAMP}.zip"

docker cp "${CONTAINER}:/tmp/gitea-dump-${STAMP}.zip" "${BACKUP_DIR}/gitea-dump-${STAMP}.zip"
docker exec "$CONTAINER" rm -f "/tmp/gitea-dump-${STAMP}.zip"

echo "[$(date)] Wrote ${BACKUP_DIR}/gitea-dump-${STAMP}.zip"

# Prune old dumps, keeping the most recent $KEEP.
ls -1t "${BACKUP_DIR}"/gitea-dump-*.zip 2>/dev/null | tail -n +$((KEEP + 1)) | while read -r old; do
  echo "[$(date)] Pruning old dump: $old"
  rm -f "$old"
done

echo "[$(date)] Backup complete."
