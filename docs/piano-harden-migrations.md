# Piano — migrazioni a prova di casini

## Causa radice del casino in produzione

`docker-compose.prod.yml` sovrascrive `command:` di ogni servizio, quindi
`entrypoint.prod.sh` (che esegue `db:migrate`) non viene mai eseguito:
il container web parte con `rails s` diretto e le migrazioni restano `down`.
In produzione `schema_migrations` era fermo a `20261201000000` e mancava
`operation_withdrawals` → 500 su `GET /operations/:id.json`.

Storia passata: migrazioni cancellate/rinominate dopo il merge e un timestamp
futuro (`20261204000000` → `InvalidMigrationTimestampError`).

## Interventi

1. Uniformato prod image vs compose: il GHA builda l'immagine prod da
   `Dockerfile.prod`, il cui entrypoint (`entrypoint.prod.sh`) esegue
   `bundle exec rails db:migrate` prima di `rails s`. Si rimuove l'override
   `command:` del servizio `as` in `docker-compose.prod.yml` così il container
   parte con l'entrypoint dell'immagine e le migrazioni girano a ogni avvio.
   Rails usa advisory lock su MySQL, quindi è safe anche con più repliche.
2. `strong_migrations` nel Gemfile + initializer: blocca a runtime le
   migrazioni non sicure (add_column con default, remove_column, add_index
   non concurrent, ecc.) in dev e prod; in test resta permissivo.
3. `bin/check-migrations <base-ref>`: script che fallisce se una migrazione
   già presente nel base ref viene modificata o cancellata, se i timestamp
   sono duplicati o nel futuro (> now + 1 giorno, stessa regola di Rails).
4. Job CI `migration-guard` in `pr-gate.yml` (fetch-depth: 0): esegue lo
   script contro `origin/master` e verifica che `db:drop db:create db:migrate`
   da zero produca uno `schema.rb` identico (`git diff --exit-code`).
5. Regole in `AGENTS.md`: mai modificare/cancellare migrazioni già in master;
   generare sempre con `bin/rails g migration`; mai `safety_assured` alla
   cieca — se blocca, la migrazione va resa safe davvero.

## Verifica

- `bin/check-migrations origin/master` in locale → pass.
- `docker compose exec web bin/rails db:migrate` → no-op (tutto up).
- Test rapidi nel container dopo l'aggiunta della gem.
- YAML del workflow validato.
