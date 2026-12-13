#!/bin/bash
set -e

rm -f tmp/pids/server.pid

echo "--- WAIT FOR DATABASE ---"
until mysqladmin ping -h"${MYSQL_HOST:-db}" -u"${MYSQL_USER}" -p"${MYSQL_PASSWORD}" --silent; do
  echo "In attesa del database..."
  sleep 2
done

echo "--- DB MIGRATION ---"
bundle exec rails db:migrate

# Fail fast if any migration is still down: never start the app on a
# partially migrated schema.
if bundle exec rails db:migrate:status 2>/dev/null | grep -q 'down'; then
  echo "ERROR: pending/down migrations after db:migrate — not starting"
  exit 1
fi
echo "--- DB MIGRATION OK ---"

echo "--- CACHE CLEAR ---"
bundle exec rails runner "Rails.cache.clear" || echo "WARN: cache clear failed, continuing"

echo "--- START SERVER ---"
exec bundle exec rails s -p 3000 -b '0.0.0.0'
