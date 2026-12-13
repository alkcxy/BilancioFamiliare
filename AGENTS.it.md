# BilancioFamiliare

BilancioFamiliare è un'applicazione di gestione del bilancio familiare. Ha un backend API REST in Ruby on Rails e un frontend Vue 3 (SPA) compilato con Vite.

> Versione italiana di `AGENTS.md` (la fonte è `AGENTS.md`; `CLAUDE.md` e `GEMINI.md` sono symlink ad essa). In caso di discordanza prevale la versione inglese.

## Panoramica del progetto

- **Architettura:** Backend Rails 8.1.x / Frontend Vue 3 + Vite (SPA).
- **Tecnologie backend:** Ruby on Rails, MySQL/MariaDB, ActionCable (aggiornamenti real-time), JWT + Authelia SSO (autenticazione), Prometheus (monitoraggio).
- **Tecnologie frontend:** Vue 3 (Composition API, `<script setup>`), Vite, Pinia, Vue Router 4, Bootstrap 5, Chart.js / vue-chartjs (visualizzazione dati).
- **Modelli principali:**
  - `Operation`: singole transazioni finanziarie (entrate/uscite).
  - `Type`: categorie delle operazioni, con strutture gerarchiche (master-type) e limiti di spesa.
  - `Withdrawal`: prelievi di contante o movimenti bancari specifici.
  - `OperationWithdrawal`: modello ponte che collega le spese ai prelievi che le hanno finanziate (many-to-many).
  - `User`: utenti dell'applicazione con autenticazione.

## Build ed esecuzione

**Tutte le operazioni di sviluppo, test e build vanno eseguite esclusivamente via Docker (`docker compose`).**

### Prerequisiti

- Docker e Docker Compose
- File `.env` con `MYSQL_USER`, `MYSQL_PASSWORD` e `MYSQL_HOST`

### Comandi comuni

```bash
# Avvia lo stack completo
docker compose up

# Build da zero (usare quando cambiano le dipendenze)
docker compose build --no-cache

# Avvia lo stack e aspetta che sia pronto (bundle install gira dentro entrypoint.sh)
docker compose up -d
docker compose logs -f web   # aspetta finché non appare "AVVIO SERVER RAILS", poi Ctrl-C

# Test backend (solo a stack avviato — le gemme sono installate da entrypoint.sh all'avvio)
docker compose exec web bin/rails test

# Test frontend (Vitest + Vue Test Utils)
docker compose exec web yarn test

# Migrazioni del database
docker compose exec web bin/rails db:migrate

# Dev server HMR del frontend (Vite serve una build statica autoBuild di default — è opt-in)
docker compose exec web bin/vite dev   # poi apri http://localhost:3036

# IMPORTANTE: `docker compose run --rm web bin/rails <cmd>` scavalca entrypoint.sh
# e fallisce con GemNotFound. Usa sempre `exec` su un container in esecuzione.
```

### Locale (senza Docker) — solo se Docker non è disponibile

```bash
bundle install && yarn install
bin/rails db:create db:migrate db:seed
bin/rails s
yarn vite dev   # dev server HMR del frontend
```

## Produzione e CI

- **Prima di taggare una release, il branch di default locale deve essere pulito e allineato**: `git fetch origin`, poi `git status` pulito e `git rev-parse HEAD` == `git rev-parse origin/master`. Dopo il tag, verifica che `git rev-parse vX.Y.Z^{commit}` punti al commit di merge previsto. Mai taggare da una checkout vecchia o sporca — un tag sul commit sbagliato pubblica un'immagine sbagliata.
- L'immagine di produzione è costruita dal workflow GitHub Actions `docker-build.yml` da **`Dockerfile.prod`** (push su Docker Hub come `alkcxy/bilancio:<tag>` al push su `master`, ai tag `v*` e alle PR con etichetta `build-docker`).
- La produzione gira con `docker compose -f docker-compose.yml -f docker-compose.prod.yml up` con `BILANCIO_VERSION` impostata. Il servizio `as` deve mantenere il CMD di default dell'immagine (`entrypoint.prod.sh`, che esegue `db:migrate` prima di `rails s`) — vedi la sezione Migrazioni.
- `pr-gate.yml` gira a ogni PR verso `master`: test Rails, test frontend, check delle basi dei Dockerfile e job `migration-guard` (`bin/check-migrations origin/master` + diff dello schema migrando da zero).
- Lavora su ogni storia nel suo git worktree in `.worktrees/<nome-storia>/` (es. `.worktrees/harden-migrations`), tenendo il checkout principale sul proprio branch; non fare mai stash/checkout nell'albero principale per cambiare storia.

## Storico delle migrazioni

L'upgrade Rails 5.2 → 8.1 e la riscrittura AngularJS → Vue 3/Vite (PR #84) sono entrambi **completi** — non c'è un piano di migrazione attivo (`PLAN.md` e una `MIGRAZIONE.md` locale, entrambi superati, sono stati rimossi). Per rationale e note passo-passo vedi `docs/rails-upgrade.md`, `docs/angularjs-to-vue.md`, `docs/bootstrap-4-to-5-playbook.md` e `docs/database-upgrade.md`. `docs/rails-upgrade-agent-playbook.md` è un playbook riutilizzabile e agnostico, tenuto per il prossimo bump di versione maggiore.

## Convenzioni di sviluppo

- **Backend:** convenzioni standard di Rails. I modelli usano hook `before_save` per normalizzare le colonne `year`, `month`, `day` per query efficienti.
- **La nuova logica di business vive nel backend, mai nel frontend.** Per i lavori nuovi, totali, medie, saldi e riepiloghi sono calcolati lato server e inviati già pronti — aggiungi/estendi un endpoint JSON invece di ricalcolare lato client. Debito noto: i totali di visualizzazione in `TableMonth`/`TableYear`/`YearView`/`WithdrawalShow`/`OperationForm` (via `sumAmounts` in `app/frontend/utils/operationsGrouping.ts`) sono ancora calcolati lato client; tracciati come storie di follow-up, non rifattorizzarli di passaggio.
- **Frontend:** Vue 3 SFC in `app/frontend/` (entry point `app/frontend/entrypoints/application.ts`), serviti via `vite_javascript_tag` dal layout `vue` (`app/views/layouts/vue.html.erb`).
- **API/Auth:** JWT (token in `sessionStorage`, inviato tramite il wrapper fetch `lib/api.ts` e lo store Pinia `stores/auth.ts`) più Authelia SSO (`SsoController`; vedi `docs/authelia-production-setup.md`).
- **Nomi:** i modelli sono in inglese (`Operation`, `Withdrawal`), ma parte della terminologia DB/dominio usa il contesto italiano (`Bilancio`, `Operazioni`).
- **Strategia Docker:** build di immagini immutabili con `--no-cache` per evitare conflitti dei mount dei volumi. Il `Gemfile` usa `source 'http://rubygems.org'` per aggirare problemi SSL.

## Migrazioni

- Non modificare, rinominare o cancellare mai un file di migrazione già mergiato in `master`. Aggiungine una nuova. `bin/check-migrations origin/master` (eseguito in CI a ogni PR) fallisce la build altrimenti.
- Finché la PR è ancora aperta, modificare/comprimere/cancellare le migrazioni aggiunte dalla stessa branch va bene — il guard confronta solo con `master`, quindi quei file risultano come `A` e passano. Il congelamento parte al momento del merge.
- Se `migration-guard` fallisce su M/D/R/C: ripristina il file originale con `git checkout origin/master -- db/migrate/<file>` ed esprimi la correzione come NUOVA migrazione (`bin/rails g migration ...`), esegui `bin/rails db:migrate` in dev e committa il nuovo file più lo `db/schema.rb` aggiornato. Mai modificare il vecchio file, anche se non è mai stato deployato in produzione — il guard non può saperlo.
- Genera sempre le migrazioni con `bin/rails generate migration` così il timestamp è valido; non scrivere mai a mano timestamp futuri (Rails alza `InvalidMigrationTimestampError`).
- `strong_migrations` blocca a runtime le migrazioni non sicure in development e production. Se ne blocca una, rendila sicura (o usa `safety_assured` solo dopo aver verificato che è davvero sicura su MariaDB 10.5) — non disabilitare mai la gemma.
- L'immagine di produzione è costruita da GHA da `Dockerfile.prod`, il cui entrypoint (`entrypoint.prod.sh`) esegue `bundle exec rails db:migrate` prima di `rails s`. `docker-compose.prod.yml` non deve sovrascrivere il `command` del servizio `as`, altrimenti le migrazioni vengono saltate di nuovo. Dopo aver tirato `master` sul server, riavvia il container `as` e verifica che `bin/rails db:migrate:status` non mostri nulla di `down`.
- Dopo ogni migrazione, `db/schema.rb` va committato e deve corrispondere all'output di `db:migrate`; il job CI `migration-guard` lo verifica migrando da zero.

## Gotcha

- **`app/javascript/` è codice morto.** Contiene ancora la vecchia app AngularJS (`bilancio-familiare.js`, `*-directives.js`, `packs/application.js`, ...) ed è tracciato in git, ma nulla lo carica — l'unico layout in uso (`vue.html.erb`) renderizza l'entry point Vite/Vue. Non editarlo; il frontend vivo è interamente in `app/frontend/`.
- **`config/shakapacker.yml`, `bin/webpack*`, `bin/shakapacker-dev-server` sono resti orfani** della vecchia build pre-Vite. La config attiva è `config/vite.json` / `vite.config.ts` via la gemma `vite_rails` — la loro presenza non è prova che l'app usi ancora Shakapacker.

## File chiave

- `app/models/` — logica di business e modelli.
- `app/controllers/vue_controller.rb` — entry point della SPA (renderizza il layout `vue`; il routing è lato client via Vue Router).
- `app/frontend/entrypoints/application.ts` — entry point del frontend (monta Vue + Pinia + Vue Router).
- `app/frontend/{App.vue,views/,components/,stores/,router/,lib/}` — SFC Vue, store Pinia, router, client API.
- `config/routes.rb` — definizioni delle route API e frontend.
- `docker-compose.yml` — ambiente di sviluppo locale (immagine da `Dockerfile`).
- `Dockerfile.prod` + `entrypoint.prod.sh` — immagine di produzione e suo entrypoint (esegue `db:migrate` poi `rails s`).
- `docker-compose.prod.yml` — override di produzione; non deve sovrascrivere il `command` del servizio `as`.
- `.github/workflows/` — `pr-gate.yml` (check delle PR), `docker-build.yml` (build/push immagine), `test.yml`.
- `bin/check-migrations` — script guard delle migrazioni (CI + locale).
- `.worktrees/` — worktree git per storia.
