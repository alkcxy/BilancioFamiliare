# Piano — Forecast spese future (issue #196)

## 1. Cosa dice l'issue

- Tabella `recurrence_rules`: `operation_id` (belongs_to, una regola per master), `rule` JSON
  (interval, type giorni/settimane/mesi, week, wday, day_of_month, last_date), `active` boolean.
- `Repeatable` rifatto come proiezione virtuale: master su `operations` + `recurrence_rules`
  sono le uniche righe salvate. Niente `after_create` che salva figlie, niente broadcast per figlie.
- Viste e sommari (`period_summary`, `spending_vs_income`, viste calendario future) includono le
  occorrenze virtuali con flag `planned`, distinte dalle reali. I totali storici non cambiano.
- Forecast 12 mesi (backend, non salvato): per mese e per categoria, da (a) ricorrenze esplicite
  e (b) media storica per categoria sugli ultimi 12 mesi (tipi di spesa `-`), confrontato con
  `avg_monthly_income_12m` → avanzo/disavanzo previsto. Endpoint `GET /operations/forecast.json`.
- Vista: card "Previsione" in home.
- Non-happy: regola senza `last_date_repeat` (proietta fino all'orizzonte), intervalli non
  validi (regola saltata), `active = false` (saltata), categorie disattivate (contano storicamente).
- Migrazione: backfill da master esistenti **non identificabili** (`repeat` era `attr_accessor`
  non persistito, nessuna colonna lo marca) → le regole si ricreano a mano. La migrazione crea
  solo la tabella.

## 2. Ambiente

- Stack docker locale `bilanciofamiliare` (web + db), worktree `.worktrees/issue-196-forecast`
  montato in `/bilancio/.worktrees/issue-196-forecast`.
- Test: `docker compose exec web bash -c 'cd /bilancio/.worktrees/issue-196-forecast && bin/rails test <file>'`
- Migrazioni: `docker compose exec web bash -c 'cd /bilancio/.worktrees/issue-196-forecast && bin/rails db:migrate'`
  poi commit di `db/schema.rb`.

## 3. Prerequisiti / decisioni

- MariaDB 10.5 via mysql2: colonna `json` supportata (longtext + check). `strong_migrations` attivo:
  la migrazione è solo `create_table`, safe di per sé.
- La logica di calcolo date della vecchia `after_create` viene replicata fedelmente nella
  proiezione virtuale (stessi test sulle date: day_of_month con clamp, weekday mensile, settimanale).
- Anti-doppia-count nel forecast: la media storica per tipo esclude le operazioni master con
  regola attiva (sono proiettate dalla regola); le altre operazioni storiche restano nella media.
- Forecast: per tipo foglia (coerente con `spending_by_type_detail` di `period_summary`).
- `period_summary`: le occorrenze planned entrano nei totali solo per periodi interamente futuri
  (`year > oggi`, oppure stesso anno e mese > mese corrente); sempre esposti anche come campi
  separati `planned`/`planned_total`/`planned_by_type`. Periodi storici e corrente: solo reali.
- `spending_vs_income`: `current_month` guadagna `planned` (lista occorrenze del mese corrente con
  data >= oggi, flaggate `planned: true`, non nei totali) — le virtuali sono incluse ma distinte.
- `calendar_month`/`calendar_year` per periodi futuri: in coda le occorrenze virtuali
  serializzate con `planned: true`, `id: null`, `master_id`. Cache jbuilder: chiave dedicata per le
  non persistite.
- Form: gli stessi parametri `repeat*` restano validi; il concern li persiste su `recurrence_rules`
  (upsert se `repeat=1`, `active=false` se `repeat=0`).

## 4. Strategia di test

- Minitest esistente, red-green: `test/models/concerns/repeatable_test.rb` riscritto (niente più
  figlie fisiche/broadcast; persistenza regola; proiezione virtuale e casi limite),
  nuovo `test/models/operation_forecast_test.rb`, test controller per `forecast` e per
  `period_summary` futuro (planned nei totali) / passato (invariato).
- API token: `forecast` entra in `API_TOKEN_ACTION_SCOPES` con `operations:read`.
- Test plan manuale nel body della PR.
