# BilancioFamiliare

Applicazione di gestione del bilancio familiare. Backend API JSON in Rails 8.1, frontend Vue 3 + Vite.

> Versione italiana di `README.md`. In caso di discordanza prevale la versione inglese.

---

## Architettura

- **Backend:** Ruby on Rails 8.1, MySQL/MariaDB, ActionCable (WebSocket), autenticazione JWT, Solid Cache, Solid Cable
- **Frontend:** Vue 3 (Composition API), Vite 6, Pinia, Vue Router 4, Chart.js 4 via vue-chartjs
- **Auth:** token JWT salvato in Pinia/sessionStorage; inviato come `Authorization: Bearer <token>` a ogni richiesta API. In produzione Authelia SSO fa da fronte all'app (vedi `docs/authelia-production-setup.md`)

---

## Prerequisiti

- Docker e Docker Compose
- Un file `.env` nella radice del progetto con le variabili:

```
MYSQL_USER=root
MYSQL_PASSWORD=root
MYSQL_HOST=db
GEM_MIRROR=
```

`GEM_MIRROR` (opzionale) permette a `entrypoint.sh` di instradare RubyGems attraverso un mirror (URL completo, credenziali incluse, utile dietro proxy con TLS interception). Lascialo vuoto per usare rubygems.org direttamente.

---

## Avviare l'applicazione

### Avvio completo

```bash
docker compose up
```

Si avviano:
- `db` — MariaDB 10.5 sulla porta 3306
- `web` — server Rails sulla porta 3000 (esegue `entrypoint.sh` che installa gemme e pacchetti JS, poi avvia Puma)

Il primo avvio richiede qualche minuto per l'installazione di gemme e pacchetti JS.

Apri `http://localhost:3000` nel browser.

### Ricostruzione dopo aver cambiato le dipendenze

Quando cambiano `Gemfile` o `package.json`:

```bash
docker compose build --no-cache
docker compose up
```

Il flag `--no-cache` garantisce un'immagine pulita senza layer obsoleti.

---

## Esecuzione dei test

La suite di test gira interamente nel container Docker. Il servizio web deve essere in esecuzione (o almeno il servizio db).

```bash
# Tutti i test (richiede il container in esecuzione)
docker compose exec web bin/rails test

# Un file di test specifico
docker compose exec web bin/rails test test/controllers/operations_controller_test.rb

# Un test specifico per numero di riga
docker compose exec web bin/rails test test/controllers/operations_controller_test.rb:42
```

Se il container web non è già in esecuzione, avvialo prima:

```bash
docker compose up -d
# aspetta ~60s che l'entrypoint finisca l'installazione delle dipendenze
docker compose exec web bin/rails test
```

---

## Database

### Prima configurazione

```bash
docker compose exec web bin/rails db:create db:migrate
```

### Migrazioni in sospeso

```bash
docker compose exec web bin/rails db:migrate
```

### Reset (distrugge tutti i dati)

```bash
docker compose exec web bin/rails db:drop db:create db:migrate
```

### Sicurezza delle migrazioni

- Non modificare, rinominare o cancellare mai una migrazione già mergiata in `master`; aggiungine una nuova. Generala con `bin/rails generate migration` (timestamp valido).
- `strong_migrations` blocca a runtime le migrazioni non sicure in development e production (target MariaDB 10.5).
- La CI (`pr-gate.yml`, job `migration-guard`) esegue `bin/check-migrations origin/master` e verifica che migrare da zero riproduca lo `schema.rb` committato.

---

## Deploy in produzione

Il workflow GitHub Actions `docker-build.yml` costruisce l'immagine di produzione da **`Dockerfile.prod`** e la pusha su Docker Hub (`alkcxy/bilancio:<tag>`) al push su `master`, ai tag `v*` e alle PR con etichetta `build-docker`.

Sul server, la produzione si avvia con:

```bash
BILANCIO_VERSION=<tag> docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d
```

Il container `as` (web) parte con l'entrypoint dell'immagine `entrypoint.prod.sh`, che esegue `bundle exec rails db:migrate` prima di `rails s` — **non sovrascrivere il suo `command:` in `docker-compose.prod.yml`**, altrimenti le migrazioni in sospeso vengono saltate. Dopo ogni deploy, verifica che `bin/rails db:migrate:status` non mostri nulla di `down`.

---

## Lavorare con i git worktree

Ogni storia ha il suo worktree in `.worktrees/<nome-storia>/`, così il checkout principale resta sul suo branch:

```bash
git worktree add .worktrees/<nome-storia> feature/<nome-storia>
```

---

## Sviluppo frontend

Vite gira in modalità `autoBuild` di default (build statica servita da Rails). Per avere l'hot-module replacement durante lo sviluppo:

1. Avvia Rails normalmente: `docker compose up`
2. In un secondo terminale, avvia il dev server Vite dentro il container:

```bash
docker compose exec web bin/vite dev
```

Oppure esegui Vite in locale (fuori Docker) se Node.js è installato:

```bash
yarn install
yarn vite dev
```

Poi apri `http://localhost:3036` (il dev server Vite fa da proxy verso Rails su 3000).

---

## Struttura del progetto

```
app/
  controllers/        # Controller API Rails + VueController (entry SPA)
  models/             # Operation, OperationWithdrawal, Type, Withdrawal, User
  channels/           # OperationChannel (ActionCable)
  views/
    layouts/vue.html.erb   # guscio SPA (solo <div id="app">)
    operations/            # viste JSON jbuilder
    types/
    withdrawals/
    users/
  frontend/                # sorgente Vue 3 (compilato da Vite)
    entrypoints/
      application.ts       # entry point Vite
    stores/
      auth.ts              # stato auth JWT (Pinia)
      operations.ts        # cache operazioni per anno (Pinia)
    lib/
      api.ts               # wrapper fetch (aggiunge header Authorization)
      cable.ts             # consumer ActionCable
    router/
      index.ts             # 24 route
    views/                 # componenti pagina Vue
    components/            # componenti Vue riutilizzabili
    utils/
      operationsGrouping.ts   # funzioni pure di raggruppamento/filtro
      chartData.ts            # builder di dataset per i grafici
config/
  routes.rb            # route API + root → vue#index (fallback SPA)
  cable.yml            # adapter Solid Cable
db/
  migrate/             # migrazioni ActiveRecord
  schema.rb
docs/
  rails-upgrade.md     # note upgrade Rails 5.2 → 8.1
  angularjs-to-vue.md  # note migrazione frontend
  database-upgrade.md  # guida migrazione DB di produzione
.github/workflows/     # pr-gate.yml (check PR), docker-build.yml (build immagine)
bin/check-migrations   # guard delle migrazioni (CI + locale)
docker-compose.yml     # stack di sviluppo
Dockerfile             # immagine di sviluppo
docker-compose.prod.yml + Dockerfile.prod + entrypoint.prod.sh  # produzione
.worktrees/            # worktree git per storia (gitignored)
```

---

## Approfondimenti

- [Note sull'upgrade Rails 5.2 → 8.1](docs/rails-upgrade.md)
- [Note sulla migrazione AngularJS → Vue 3](docs/angularjs-to-vue.md)
- [Guida alla migrazione del DB di produzione](docs/database-upgrade.md)
