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

echo "--- START SERVER ---"
exec bundle exec rails s -p 3000 -b '0.0.0.0'
