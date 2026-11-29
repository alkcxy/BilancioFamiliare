# Piano — issue #147: home page top spese mese corrente per categoria con tetto

## Issue
#147 — home page: card con top 5 spese del mese corrente per importo assoluto, top 5 per sforamento assoluto (EUR) sul tetto, top 5 per sforamento % sul tetto.

## Ambiente
- Stack docker del progetto non su: test frontend via Vitest in locale (node v26 + npm install; node_modules era root-owned → sistemare permessi o reinstall).
- Backend non toccato: la feature è solo frontend, usa `operationService.month(year, month)` (dati già in cache per anno).

## Approccio
1. `app/frontend/utils/spendingLimit.ts` — estrae `limitAmount` da operationService + nuova `effectiveRoof(type, dateStr)` (spending_limit applicabile al mese corrente, altrimenti spending_roof). `operationService` riusa la util (API invariata).
2. `app/frontend/utils/monthSpendingTop.ts` — funzione pura: raggruppa spese (sign '-') per `type.name`, calcola totale, tetto effettivo, sforamento EUR e %, restituisce le 3 top-5.
3. `app/frontend/components/MonthSpendingTop.vue` — carica il mese corrente, renderizza le 3 liste in una card; mountato in cima a `HomeView.vue`.
4. Test: `app/frontend/__tests__/monthSpendingTop.test.ts` (grouping, ordinamenti, Risoluzione tetto limit vs roof, overage EUR/%, solo spese) + test util spendingLimit.

## Test
- `vitest run` in locale (o `docker-compose exec web yarn test` se lo stack parte).
- Nessun endpoint nuovo → nessun test cross-user da aggiungere; la card legge solo dati già autorizzati.
