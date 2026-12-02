# Piano — clean URL routing (hash → history API)

## Valutazione di fattibilità e costo

**Costo: basso. Implementabile.**

- L'app è una SPA servita da Rails dalla root (`root => vue#index`, layout `vue.html.erb`), quindi `createWebHistory()` con base `/` è coerente con il deploy attuale: nessun sotto-percorso, nessun `base` in `vite.config.ts` da cambiare (il default di Vite è `/`, quello di `createWebHistory()` è `/`).
- Tutte le chiamate API del frontend usano già il suffisso `.json` (`/operations.json`, `/operations/123.json`, `/login.json`, `/users.json`, …). Unica eccezione: `GET /auth/sso` (fetch senza estensione), che resta una route Rails esplicita prima del catch-all.
- Gli unici link hardcoded con `/#/` sono i due bottoni "Apri" duplicati in `OperationForm.vue`. Tutti gli altri link sono `router-link :to="..."` / `router.push("...")` con path assoluti già puliti: con `createWebHistory` generano URL puliti senza altre modifiche.

## Problema da risolvere lato Rails

Oggi una navigateur diretto su `/operations/123` (HTML) intercetta la route API `GET /operations/:id` → `OperationsController#show` → `authorize` → **401** (la navigazione browser non manda l'header `Authorization`). Serve quindi:

1. **Constrain delle route API al formato JSON**: le `resources` (operations, types, withdrawals, users) vengono racchiuse in `constraints ->(req) { req.format.json? }`, così `/operations/123` in HTML non matcha l'API e cade nel catch-all, mentre `/operations/123.json` continua a funzionare identico.
2. **Catch-all SPA in fondo a `routes.rb`**: `get '*path', to: 'vue#index', format: false` con constraint che esclude `/cable` (ActionCable è montato automaticamente dopo le route dell'app da `config.action_cable.mount_path = '/cable'` e deve restare raggiungibile) e richiede `Accept: text/html` (le richieste di asset mancanti continuano a dare 404 invece di ricevere l'HTML della SPA).
3. **`get '/login' => 'sessions#new'` viene rimossa**: non esiste il template `sessions/new` (darling 500) e con gli URL puliti la rotta SPA `/login` deve essere servita dalla SPA anche su refresh diretto. Resta `post '/login'` (il frontend usa `/login.json`).

## Modifiche frontend

- `app/frontend/router/index.ts`: `createWebHashHistory()` → `createWebHistory()`; all'import, shim one-time che riscrive i vecchi bookmark `/#/path` in `/path` via `history.replaceState` prima che il router legga la location (compatibilità link condivisi/bookmark).
- `app/frontend/views/operations/OperationForm.vue`: i due `:href="`/#/operations/${m.id}`" diventano `:href="router.resolve(`/operations/${m.id}`).href"` (con web history produce `/operations/123`).
- `app/frontend/__tests__/logoutRoute.test.ts`: il mock di `vue-router` passa da `createWebHashHistory` a `createWebHistory`.
- `vite.config.ts`: **nessuna modifica** (base `/` corretto, app servita dalla root del dominio).

## Strategia di test

- **Frontend (Vitest, locale, verdi in questo worktree)**:
  - `app/frontend/__tests__/cleanUrlRouting.test.ts` (nuovo): il router usa web history — dopo `router.push('/operations/123')` `window.location.pathname === '/operations/123'` e `hash === ''`; back/forward (`history.back()`) torna indietro; lo shim riscrive `/#/operations/5` → `/operations/5` al caricamento del modulo.
  - `OperationForm.test.ts`: nuovo test — il link "Apri" dei duplicati ha `href="/operations/<id>"` senza hash.
  - `logoutRoute.test.ts`: mock aggiornato.
- **Backend (Rails, scritti ma NON eseguibili in locale — no Ruby: "da verificare su Docker")**:
  - `test/controllers/vue_controller_test.rb` esteso: `GET /operations/123`, `/operations/new`, `/operations/2024/03`, `/types/5/edit`, `/login` → 200 con `id="app"` (SPA servita, non 401); `GET /operations/123.json` → 401 JSON (l'API non è inghiottita dal catch-all); `GET /cable` → non restituisce l'HTML della SPA; `POST /path-sconosciuto` → 404 (catch-all solo GET); `assert_recognizes` su catch-all e route API.
- Suite completa locale: `npx vitest run`.

## Acceptance criteria → copertura

- Navigazione diretta a `/operations/123` carica la vista Vue corretta → catch-all Rails + test Rails + test router web history.
- Back/forward browser → `createWebHistory` + test `history.back()` in jsdom.
- Nessun link rotto → grep `/#/` (solo i 2 "Apri", fixati) + test href + test Rails che `/login` serve la SPA.

## Rischi / note

- Vecchi link/bookmark con `/#/...`: gestiti dallo shim di redirect (testato).
- Dev server Vite opt-in su `:3036` (`bin/vite dev`): la navigazione diretta su path puliti lì non è servita (come oggi per qualsiasi path non-hash); il flusso supportato resta Rails su `:3000` con autoBuild.
- Asset statici in `public/` sono serviti dal middleware `ActionDispatch::Static` prima del router: non impattati dal catch-all.
