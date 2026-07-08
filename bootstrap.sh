#!/usr/bin/env bash
# Tier-0 bring-up for the home lab bootstrap stack (Gitea + Postgres + Dockhand).
#
# This stack is deployed BY HAND, not by Dockhand-from-Gitea. It is the layer
# that Gitea itself runs on, so it must never depend on Gitea being up.
# Run this from a local clone on the host (nerdserve).
set -euo pipefail

cd "$(dirname "$0")"

if [[ ! -f .env ]]; then
  echo "ERROR: .env not found next to compose.yml." >&2
  echo "       Copy .env.example to .env and fill in the real secrets," >&2
  echo "       or restore .env from backup (see RECOVERY.md)." >&2
  exit 1
fi

echo "Bringing up the bootstrap stack..."
docker compose up -d

echo
docker compose ps
echo
echo "Done. Gitea should come up at http://<host>:3001, Dockhand at :3009."
