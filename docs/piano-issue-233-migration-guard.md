# Piano — issue #233: migration-guard non esegue mai le migrazioni

## Cosa dice l'issue

Il passo 2 del job `migration-guard` (`bin/rails db:drop db:create db:migrate` +
`git diff --exit-code db/schema.rb`) non esegue mai una migrazione: su DB vuoto
`db:migrate` chiama `initialize_database`, che non trovando `schema_migrations`
carica `db/schema.rb` invece di lasciare il DB vuoto. Tutte le versioni risultano
già applicate, zero migrazioni eseguite, e il diff finale confronta schema.rb con
se stesso. Conseguenza: una migrazione rotta passa la CI (caso reale in PR #232).

In più la storia from-zero non è eseguibile: le migrazioni 2016 creano FK verso
tabelle create da migrazioni successive.

## Soluzione (procedura già verificata a mano dall'issue)

Sostituire il passo 2 in `.github/workflows/pr-gate.yml` con:

1. `git show origin/master:db/schema.rb > tmp/master_schema.rb`
2. `SCHEMA=tmp/master_schema.rb bin/rails db:drop db:create db:schema:load`
   (il load marca come applicate tutte le versioni fino a quella di master)
3. `bin/rails db:migrate` — ora esegue SOLO le migrazioni nuove della PR
4. `git diff --exit-code db/schema.rb` — il dump deve corrispondere a quello committato

`bin/check-migrations` resta invariato. Attenzione: la variabile `SCHEMA` va solo
sul comando `db:schema:load`, non su `db:migrate` (altrimenti il dump finirebbe
in tmp/master_schema.rb invece che in db/schema.rb).

Tre guard aggiunti in review avversativa (finding del subagent coverage):

- **RAILS_ENV=test obbligatorio**: lo step fa db:drop; senza il guard un'esecuzione
  locale senza RAILS_ENV cancellerebbe il DB di sviluppo.
- **Migrazione backdated**: una migrazione nuova con timestamp ≤ versione dello
  schema di master verrebbe marcata come applicata dal load e mai eseguita
  (race: un'altra PR mergia una migrazione più nuova nel frattempo). Il guard
  fallisce con messaggio esplicito di rigenerarla con timestamp fresco.
- **Branch indietro su master con schema.rb cambiato**: il diff finale fallirebbe
  per deriva non attribuibile alla PR. Il guard (via `github.head_ref`) fallisce
  chiedendo il merge di origin/master nel branch.

## Verifiche di config già eseguite

- `ENV["SCHEMA"]` è rispettato da `schema_dump_path` (database_tasks.rb:472),
  usato sia da load che da dump — verificato nel gem installato nel container.
- `assume_migrated_upto_version` (schema_statements.rb:1397) inserisce in
  `schema_migrations` tutte le versioni dei file in `db/migrate` precedenti alla
  versione dello schema caricato: dopo il load dello schema di master restano
  pending solo le migrazioni nuove della PR.
- `origin/master` risolvibile in CI: già usato dal passo 1 che funziona
  (fetch-depth: 0).
- `tmp/` è gitignored (`/tmp/*`).
- DB dev = mariadb:10.5, uguale al service CI: i dump di schema coincidono.

## Ambiente

Stack docker condiviso del progetto, avviato dalla root con
`docker compose -f docker-compose.yml -f .worktrees/wt-override.yml`.
Rimontare l'override sul worktree `.worktrees/issue-233-migration-guard`
(quello attuale punta a issue-237, già mergiata e rilasciata).

## Strategia di test

1. **Red (check attuale vuoto)**: nel container, su DB scratch, eseguire i
   comandi attuali con una migrazione rotta temporanea: il check passa
   (dimostrazione del bug).
2. **Green nuova procedura**: eseguire i 4 comandi nuovi sullo stato attuale
   (nessuna migrazione nuova): deve passare e lasciare schema.rb invariato.
3. **Red nuova procedura**: aggiungere temporaneamente una migrazione rotta
   (es. `remove_foreign_key` su tabella inesistente, caso PR #232): il passo 3
   deve fallire. Rimuovere la migrazione di prova.
4. **CI reale**: push + PR; il job `migration-guard` deve essere verde.
5. **Prova negativa in CI** (criterio di accettazione 1): PR di prova con base
   master e head = branch della storia + commit con migrazione rotta; il job
   deve essere rosso. Poi chiudere la PR di prova ed eliminare il branch.

## Edge case noti

- Migrazione nuova con timestamp precedente all'ultima di master: verrebbe
  marcata come applicata dal load e saltata; ma il dump risultante differirebbe
  dallo schema.rb committato → il diff al passo 4 la cattura (se modifica lo
  schema). Migrazioni solo-dati non sono verificabili da questo check.
- AGENTS.md righe 71 e 95 descrivono il meccanismo vecchio ("migrate-from-scratch"):
  aggiornarle nella stessa PR.

## File toccati

- `.github/workflows/pr-gate.yml` (passo 2 del job migration-guard)
- `AGENTS.md` (righe 71 e 95, allineamento descrizione)
