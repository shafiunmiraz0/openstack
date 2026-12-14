#!/bin/sh
# Create a project, a user, and a project role assignment. Idempotent.
#
# Usage:
#   docker compose exec keystone /opt/lab/create-user-project.sh [project] [user] [password] [role]
#
# Defaults: project=demo, user=demo, password=$DEMO_PASS, role=member.
# The bootstrap already creates demo/demo; use this for extra users.
set -eu

OS_CLI="${OS_CLI:-/opt/lab/os-cli.sh}"
PROJECT="${1:-demo}"
USER="${2:-demo}"
PASSWORD="${3:-${DEMO_PASS:-demo}}"
ROLE="${4:-member}"
DOMAIN="${DOMAIN:-Default}"

"$OS_CLI" project show "$PROJECT" >/dev/null 2>&1 \
    || "$OS_CLI" project create --domain "$DOMAIN" --description "$PROJECT project" "$PROJECT" >/dev/null

"$OS_CLI" user show "$USER" >/dev/null 2>&1 \
    || "$OS_CLI" user create --domain "$DOMAIN" --password "$PASSWORD" "$USER" >/dev/null

"$OS_CLI" role add --project "$PROJECT" --user "$USER" "$ROLE" >/dev/null

echo "== project"
"$OS_CLI" project show "$PROJECT" -f value -c id -c name -c enabled
echo "== user"
"$OS_CLI" user show "$USER" -f value -c id -c name -c enabled
echo "== role assignment"
"$OS_CLI" role assignment list --project "$PROJECT" --user "$USER" -f value -c Role -c User -c Project
