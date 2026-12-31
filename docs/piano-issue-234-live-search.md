# Piano — Issue #234: Ricerca live nelle pagine elenco (categorie, trasferimenti, operazioni)

## Cosa dice l'issue

1. **Categorie** (`TypesList.vue`): nuovo campo di ricerca live per nome; l'issue chiede di valutare anche la descrizione → includiamo entrambi (name OR description LIKE).
2. **Trasferimenti** (`TransfersList.vue`): nuovo campo di ricerca live per nota, conti di uscita/entrata e categoria.
3. **Operazioni** (`OperationsList.vue`): la ricerca esistente diventa live — scatta dopo 3 caratteri, senza pulsante "Cerca"; sotto i 3 caratteri nessuna ricerca; cancellando il campo l'elenco torna completo; debounce 300 ms lato client.

Note tecniche dell'issue: param `q` stile operations su `TypesController#index` e `TransfersController#index`; valutare API token per i due endpoint; request test backend + test frontend per il comportamento live.

## Ambiente

- Stack docker locale attivo (`bilanciofamiliare-web-1` + `db`); worktree `.worktrees/issue-234-live-search` montato su `/bilancio` tramite `.worktrees/wt-override.yml` (verificato con `docker inspect`).
- Test backend: `docker compose exec web bash -c 'cd /bilancio && bin/rails test'`; test frontend: `docker compose exec web yarn test` (nel worktree montato).
- Spazio disco: 15% libero su `/` — sopra la soglia del 10%.

## Verifiche di config eseguite

- Nessuna nuova dipendenza: il debounce usa il pattern già consolidato nel progetto (`clearTimeout` + `setTimeout` in watcher, con `vi.useFakeTimers()` nei test — es. `OperationForm.vue:165-181`).
- API token: `TypesController#index` è già mappato in `API_TOKEN_ACTION_SCOPES` con `types:read`, `TransfersController#index` con `transfers:read`. Il param `q` è un filtro sulla stessa action `index`: **nessun nuovo scope necessario**, default-deny invariato. Da aggiornare solo `docs/api-operations.md` (righe della tabella scope per `types:read` e `transfers:read` con nota sul param `q` opzionale).

## Decisioni interpretative

- **Sotto i 3 caratteri** (1–2): nessuna ricerca → il loader passa `q` solo se `key.length >= 3`, altrimenti `undefined` (elenco completo). Così "cancellando il campo l'elenco torna completo" è soddisfatto dallo stesso meccanismo, e con 1–2 caratteri la lista mostra l'elenco non filtrato.
- **Categorie**: ricerca su name OR description (l'issue dice "valutare anche la descrizione").
- **Trasferimenti**: ricerca su note, nome conto di uscita, nome conto di entrata, nome categoria (sottoquery `Account`/`Type` con LIKE, stesso stile di `OperationsController#index`).

## Modifiche pianificate

### Backend
1. `app/controllers/types_controller.rb` — `index`: filtro `params[:q]` con `name like :key or description like :key` prima di `paginate_list`.
2. `app/controllers/transfers_controller.rb` — `index`: filtro `params[:q]` su `movements.note`, `from_account_id`/`to_account_id` in (conti con nome LIKE), `type_id` in (categorie con nome LIKE).
3. `docs/api-operations.md` — nota sul param `q` opzionale per `GET /types.json` e `GET /transfers.json`.

### Frontend
4. `app/frontend/lib/cachedList.ts` — `makePagedList.getPage(page, q?)`: secondo param opzionale che aggiunge `&q=...` alla query string; retrocompatibile (getList/fetchAllPages chiamano con solo `page`).
5. `app/frontend/composables/useLiveSearch.ts` — nuovo composable: `key` ref + watch con debounce 300 ms che invoca un callback; cleanup del timer in `onUnmounted`. Soglia MIN_CHARS = 3 gestita nel loader delle view.
6. `app/frontend/views/operations/OperationsList.vue` — rimozione pulsante "Cerca" e `@keyup.enter`; input collegato a `useLiveSearch`; loader passa `q` solo con >= 3 caratteri e resetta `page` a 1 a ogni ricerca.
7. `app/frontend/views/types/TypesList.vue` — nuovo input di ricerca live + loader con `q` via `typeService.getPage(page, q)`.
8. `app/frontend/views/transfers/TransfersList.vue` — come sopra con `transferService.getPage(page, q)`.

### Test (TDD: prima rossi, poi verdi)
9. `test/controllers/types_controller_test.rb` — `q` filtra per nome; `q` filtra per descrizione; senza `q` elenco completo.
10. `test/controllers/transfers_controller_test.rb` — `q` filtra per nota; per nome conto (da/a); per nome categoria; senza `q` elenco completo.
11. `app/frontend/__tests__/useLiveSearch.test.ts` — debounce 300 ms (fake timers); nessuna chiamata prima della soglia; reset.
12. Update `OperationsList.test.ts` (ricerca live senza pulsante: dopo 3 caratteri parte la chiamata con `q`, sotto soglia no, cancellando torna l'elenco completo), `TypesList.test.ts` e `Transfers.test.ts` (nuovo input live).

## Strategia di test

Automatica: request test Rails + Vitest con fake timers per il debounce. Test plan manuale nel body della PR per la verifica visiva nel browser (le tre pagine con ricerca live).

## Prerequisiti

- Nessuno esterno. Riuso: pattern `q` di `OperationsController#index`, pattern debounce esistente, `usePagedList` esistente.
