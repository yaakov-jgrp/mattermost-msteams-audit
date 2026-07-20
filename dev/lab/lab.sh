#!/usr/bin/env bash
#
# Manage the disposable local Mattermost lab used to develop / audit the
# MS Teams Meetings plugin.
#
# All accounts/data created here are FAKE and local-only. Keep the lab private
# to this VM (ports are bound to 127.0.0.1). Never connect it to a real
# Microsoft tenant or public Mattermost server.
#
# Usage:
#   dev/lab/lab.sh up        # start postgres + mattermost, wait until healthy
#   dev/lab/lab.sh deploy    # add + enable the newest built plugin bundle from dist/
#   dev/lab/lab.sh users     # create admin + two ordinary test users and a team
#   dev/lab/lab.sh status    # show container + plugin + ping status
#   dev/lab/lab.sh logs      # tail mattermost logs
#   dev/lab/lab.sh down      # stop and remove containers (keeps db volume)
#   dev/lab/lab.sh destroy   # stop and remove containers AND the db volume
#   dev/lab/lab.sh bootstrap # up + users + deploy (full lab from scratch)
#
# Docker normally needs root here (dockerd runs as root). Override with
#   DOCKER="docker" dev/lab/lab.sh ...
# if your user is in the docker group.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/docker-compose.yml"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

DOCKER="${DOCKER:-sudo docker}"
COMPOSE="$DOCKER compose -f $COMPOSE_FILE"

PLUGIN_ID="com.mattermost.msteamsmeetings"
SITE_URL="http://localhost:8065"

# Fake, local-only credentials for authorization testing.
ADMIN_USER="admin"
ADMIN_PASS="Adminpass123!"
ADMIN_EMAIL="admin@lab.local"
USER1_USER="user1"
USER1_PASS="User1pass123!"
USER1_EMAIL="user1@lab.local"
USER2_USER="user2"
USER2_PASS="User2pass123!"
USER2_EMAIL="user2@lab.local"
TEAM_NAME="lab"
TEAM_DISPLAY="Lab Team"

mmctl_local() {
  # shellcheck disable=SC2086
  $COMPOSE exec -T mattermost mmctl --local "$@"
}

wait_for_ping() {
  echo "Waiting for Mattermost ping API at $SITE_URL/api/v4/system/ping ..."
  for i in $(seq 1 60); do
    if curl -sf "$SITE_URL/api/v4/system/ping" >/dev/null 2>&1; then
      echo "Mattermost is up."
      return 0
    fi
    sleep 3
  done
  echo "ERROR: Mattermost did not become healthy in time." >&2
  return 1
}

cmd_up() {
  # shellcheck disable=SC2086
  $COMPOSE up -d
  wait_for_ping
}

cmd_users() {
  echo "Creating admin + two ordinary test users (idempotent) ..."
  mmctl_local user create --email "$ADMIN_EMAIL" --username "$ADMIN_USER" --password "$ADMIN_PASS" --system-admin --email-verified || true
  mmctl_local user create --email "$USER1_EMAIL" --username "$USER1_USER" --password "$USER1_PASS" --email-verified || true
  mmctl_local user create --email "$USER2_EMAIL" --username "$USER2_USER" --password "$USER2_PASS" --email-verified || true

  echo "Creating team '$TEAM_NAME' and adding users (idempotent) ..."
  mmctl_local team create --name "$TEAM_NAME" --display-name "$TEAM_DISPLAY" || true
  mmctl_local team users add "$TEAM_NAME" "$ADMIN_USER" "$USER1_USER" "$USER2_USER" || true

  echo "Test accounts (fake, local-only):"
  echo "  admin: $ADMIN_USER / $ADMIN_PASS (system admin)"
  echo "  user1: $USER1_USER / $USER1_PASS"
  echo "  user2: $USER2_USER / $USER2_PASS"
}

cmd_configure() {
  # Fake, local-only OAuth2 settings so the plugin passes IsValid() and activates.
  # These are NOT real Azure credentials and must never be pointed at a real tenant.
  echo "Applying FAKE local OAuth2 plugin settings (no real Microsoft tenant) ..."
  mmctl_local config set "PluginSettings.Plugins.${PLUGIN_ID}.oauth2authority" "fake-local-tenant-id"
  mmctl_local config set "PluginSettings.Plugins.${PLUGIN_ID}.oauth2clientid" "fake-local-client-id"
  mmctl_local config set "PluginSettings.Plugins.${PLUGIN_ID}.oauth2clientsecret" "fake-local-client-secret"
}

cmd_deploy() {
  local bundle
  bundle="$(ls -t "$REPO_ROOT"/dist/${PLUGIN_ID}-*.tar.gz 2>/dev/null | head -1 || true)"
  if [ -z "$bundle" ]; then
    echo "ERROR: no plugin bundle found in dist/. Run 'make dist' first." >&2
    exit 1
  fi
  local base
  base="$(basename "$bundle")"
  echo "Deploying bundle: $base"
  mmctl_local plugin add "/opt/plugin-dist/$base" || \
    mmctl_local plugin add --force "/opt/plugin-dist/$base"
  cmd_configure
  mmctl_local plugin enable "$PLUGIN_ID"
  echo "Enabled plugins:"
  mmctl_local plugin list
}

cmd_status() {
  # shellcheck disable=SC2086
  $COMPOSE ps || true
  echo "--- ping ---"
  curl -sf "$SITE_URL/api/v4/system/ping" && echo || echo "ping FAILED"
  echo "--- plugins ---"
  mmctl_local plugin list || true
}

cmd_logs() {
  # shellcheck disable=SC2086
  $COMPOSE logs --tail=100 mattermost
}

cmd_down() {
  # shellcheck disable=SC2086
  $COMPOSE down
}

cmd_destroy() {
  # shellcheck disable=SC2086
  $COMPOSE down -v
}

cmd_bootstrap() {
  cmd_up
  cmd_users
  cmd_deploy
  cmd_status
}

case "${1:-}" in
  up)        cmd_up ;;
  users)     cmd_users ;;
  configure) cmd_configure ;;
  deploy)    cmd_deploy ;;
  status)    cmd_status ;;
  logs)      cmd_logs ;;
  down)      cmd_down ;;
  destroy)   cmd_destroy ;;
  bootstrap) cmd_bootstrap ;;
  *)
    echo "Usage: $0 {up|users|configure|deploy|status|logs|down|destroy|bootstrap}" >&2
    exit 1
    ;;
esac
