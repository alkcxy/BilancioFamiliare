# BilancioFamiliare

BilancioFamiliare is a family budget management application. It features a Ruby on Rails backend providing a RESTful API and a Vue 3 frontend (SPA) built with Vite.

## Project Overview

- **Architecture:** Rails 8.1.x Backend / Vue 3 + Vite Frontend (SPA).
- **Backend Technologies:** Ruby on Rails, MySQL/MariaDB, ActionCable (Real-time updates), JWT + Authelia SSO (Authentication), Prometheus (Monitoring).
- **Frontend Technologies:** Vue 3 (Composition API, `<script setup>`), Vite, Pinia, Vue Router 4, Bootstrap 5, Chart.js / vue-chartjs (Data visualization).
- **Key Models:**
  - `Operation`: Individual financial transactions (income/expense).
  - `Type`: Categories for operations, supporting hierarchical structures (master-types) and spending limits.
  - `Transfer`: Movements of money between two own accounts (cash is tracked via transfers + account balance).
  - `User`: Application users with authentication.

## Building and Running

**All development, test, and build operations must run exclusively via Docker (`docker compose`).**

### Prerequisites

- Docker and Docker Compose
- `.env` file with `MYSQL_USER`, `MYSQL_PASSWORD`, and `MYSQL_HOST`

### Common Commands

```bash
# After cloning, once: install the local git hooks (pre-push lint on changed files)
bin/install-hooks

# Start the full stack
docker compose up

# Build from scratch (use when dependencies change)
docker compose build --no-cache

# Start the stack and wait for it to be ready (bundle install runs inside entrypoint.sh)
docker compose up -d
docker compose logs -f web   # wait until "AVVIO SERVER RAILS" appears, then Ctrl-C

# Run backend tests (only after the stack is up — gems are installed by entrypoint.sh at startup)
docker compose exec web bin/rails test

# Run frontend tests (Vitest + Vue Test Utils)
docker compose exec web yarn test

# Run database migrations
docker compose exec web bin/rails db:migrate

# Frontend HMR dev server (Vite serves a static autoBuild by default — this is opt-in)
docker compose exec web bin/vite dev   # then open http://localhost:3036

# IMPORTANT: `docker compose run --rm web bin/rails <cmd>` bypasses entrypoint.sh
# and fails with GemNotFound. Always use `exec` on a running container instead.
```

### Local (non-Docker) — only if Docker is unavailable

```bash
bundle install && yarn install
bin/rails db:create db:migrate db:seed
bin/rails s
yarn vite dev   # frontend HMR dev server
```

## Production and CI

- **Before tagging a release, the local default branch must be clean and in sync**: `git fetch origin`, then `git status` clean and `git rev-parse HEAD` == `git rev-parse origin/master`. After tagging, verify `git rev-parse vX.Y.Z^{commit}` points at the intended merge commit. Never tag from a stale or dirty checkout — a tag on the wrong commit publishes a wrong image.
- The production image is built by the `docker-build.yml` GitHub Actions workflow from **`Dockerfile.prod`** (pushed to Docker Hub as `alkcxy/bilancio:<tag>` on push to `master`, tags `v*`, or PRs labeled `build-docker`).
- Production runs via `docker compose -f docker-compose.yml -f docker-compose.prod.yml up` with `BILANCIO_VERSION` set. The `as` service must keep the image default CMD (`entrypoint.prod.sh`, which runs `db:migrate` before `rails s`) — see the Migrations section. **Image change = deploy**: bump `BILANCIO_VERSION`, `pull`, `up -d as`; migrations run automatically at container start. Never set `command:` on `as` in any compose file (the image has no ENTRYPOINT, so `command:` would replace the CMD and skip `db:migrate` — this already happened on the fahrenhe stack). After an up, verify `docker compose logs as | grep "DB MIGRATION"` and `db:migrate:status` shows no `down`.
- `pr-gate.yml` runs on every PR to `master`: Rails tests, frontend tests, Dockerfile base-image check, and the `migration-guard` job (`bin/check-migrations origin/master` + applies only the PR's new migrations on top of master's schema, then diffs `db/schema.rb`).
- Work on each story in its own git worktree under `.worktrees/<story-name>/` (e.g. `.worktrees/harden-migrations`), keeping the main checkout on its own branch; never stash/checkout the main tree to switch stories.

## Migration history

The Rails 5.2 → 8.1 upgrade and the AngularJS → Vue 3/Vite rewrite (PR #84) are both **complete** — there is no active migration plan (`PLAN.md` and a short-lived local `MIGRAZIONE.md`, both superseded mid-course, were removed). For rationale and step-by-step notes see `docs/rails-upgrade.md`, `docs/angularjs-to-vue.md`, `docs/bootstrap-4-to-5-playbook.md` and `docs/database-upgrade.md`. `docs/rails-upgrade-agent-playbook.md` is a reusable, project-agnostic agent playbook kept for the next major-version bump.

## Development Conventions

- **Backend:** Standard Rails conventions. Models use `before_save` hooks to normalize `year`, `month`, `day` columns for efficient querying.
- **New business logic lives in the backend, never in the frontend.** For new work, totals, averages, balances and summaries are computed server-side and sent ready to render — add/extend a JSON endpoint instead of recomputing client-side. Known debt: display-level totals in `TableMonth`/`TableYear`/`YearView`/`WithdrawalShow`/`OperationForm` (via `sumAmounts` in `app/frontend/utils/operationsGrouping.ts`) still compute client-side; tracked as follow-up stories, don't refactor incidentally.
- **Frontend:** Vue 3 SFCs in `app/frontend/` (entry point `app/frontend/entrypoints/application.ts`), served via `vite_javascript_tag` from the `vue` layout (`app/views/layouts/vue.html.erb`).
- **API/Auth:** JWT (token in `sessionStorage`, sent through the `lib/api.ts` fetch wrapper and the `stores/auth.ts` Pinia store) plus Authelia SSO (`SsoController`; see `docs/authelia-production-setup.md`). Personal API tokens (`ApiToken`, Bearer) are **default-deny**: only actions listed in `API_TOKEN_ACTION_SCOPES` (`application_controller.rb`) with a matching scope in `ApiToken::SCOPES` are reachable; `destroy` actions are never token-reachable (session JWT only). **Every new model/controller/action must be evaluated for token access**: add the scope(s) to `ApiToken::SCOPES`, map the action in `API_TOKEN_ACTION_SCOPES`, expose the scope in the `ApiTokensView.vue` `ALL_SCOPES` checkboxes, update `docs/api-operations.md`, and add Rails tests (403 without scope, 200/201 with scope).
- **Naming:** Model names are English (`Operation`, `Withdrawal`), but some DB/domain terminology uses Italian context (`Bilancio`, `Operazioni`).
- **Docker strategy:** Build immutable images with `--no-cache` to avoid volume-mount dependency conflicts. `Gemfile` uses `source 'http://rubygems.org'` to bypass SSL issues.

## Migrations

- Never modify, rename, or delete a migration file that is already merged into `master`. Add a new migration instead. `bin/check-migrations origin/master` (run in CI on every PR) fails the build otherwise.
- While the PR is still open, editing/squashing/deleting migrations added by the same branch is fine — the guard only compares against `master`, so those files show as `A` and pass. The freeze starts at merge time.
- If `migration-guard` fails on M/D/R/C: restore the original file with `git checkout origin/master -- db/migrate/<file>`, then express the fix as a NEW migration (`bin/rails g migration ...`), run `bin/rails db:migrate` in dev, and commit the new file plus the updated `db/schema.rb`. Never edit the old file, even if it was never deployed to production — the guard cannot know that.
- Always generate migrations with `bin/rails generate migration` so the timestamp is valid; never hand-write future timestamps (Rails raises `InvalidMigrationTimestampError`).
- `strong_migrations` blocks unsafe migrations at runtime in development and production. If it blocks one, make the migration safe (or use `safety_assured` only after checking it really is safe on MariaDB 10.5) — never disable the gem.
- The production image is built by GHA from `Dockerfile.prod`, whose entrypoint (`entrypoint.prod.sh`) runs `bundle exec rails db:migrate` before `rails s`. `docker-compose.prod.yml` must not override the `as` service `command`, or migrations are skipped again. After pulling master on the server, restart the `as` container and check `bin/rails db:migrate:status` shows no `down`.
- After every migration, `db/schema.rb` must be committed and match `db:migrate` output; the CI `migration-guard` job verifies this by loading master's `db/schema.rb` (which marks master's migration versions as applied) and running only the PR's new migrations, then diffing the resulting dump.
- The CI schema check fails with an explicit message when a new migration is not newer than master's schema version (regenerate it with a fresh timestamp), or when the branch is behind `origin/master` and `db/schema.rb` changed on master (merge `origin/master` into the branch and push again).

## Gotchas

- The old AngularJS app (`app/javascript/`) and the orphaned Shakapacker/Webpack files (`config/shakapacker.yml`, `bin/webpack*`) have been removed — they no longer exist in the repo. The live frontend is entirely under `app/frontend/`, built via `config/vite.json` / `vite.config.ts` (vite_rails gem); the only layout in use is `vue.html.erb`.

## Key Files

- `app/models/` — Core business logic and data models.
- `app/controllers/vue_controller.rb` — SPA entry point (renders the `vue` layout; routing is client-side via Vue Router).
- `app/frontend/entrypoints/application.ts` — Frontend entry point (mounts Vue + Pinia + Vue Router).
- `app/frontend/{App.vue,views/,components/,stores/,router/,lib/}` — Vue SFCs, Pinia stores, router, API client.
- `config/routes.rb` — API and frontend route definitions.
- `docker-compose.yml` — Local development environment (image built from `Dockerfile`).
- `Dockerfile.prod` + `entrypoint.prod.sh` — Production image and its entrypoint (runs `db:migrate` then `rails s`).
- `docker-compose.prod.yml` — Production overrides; must not override the `as` service `command`.
- `.github/workflows/` — `pr-gate.yml` (PR checks), `docker-build.yml` (image build/push), `test.yml`.
- `bin/check-migrations` — migration guard script (also run in CI).
- `.worktrees/` — per-story git worktrees.
