# Piano — issue #161: card della home anche su viste mese e anno

## Issue
#161 — MonthView (`/operations/:year/:month`) e YearView (`/operations/year/:year`) oggi mostrano solo titolo, navigazione, filtro tipologie, tabella e `PieChartPerUser`. Portare le card della home che hanno senso per il periodo selezionato:
- mese: barra "mese vs media entrate 12 mesi" per quello year/month + top spese del mese (generalizzare `MonthSpendingTop` ad accettare `year`+`month`) + grafico giornaliero del mese.
- anno: barra "anno vs entrate dell'anno", barra limiti di spesa, grafico mensile dell'anno, saldo totale.
- Home invariata.

## Ambiente
- Test frontend in locale con Vitest (`npm ci` fatto nel worktree, poi `npx vitest run`): baseline verde 23 file / 217 test prima della storia.
- Backend non toccato: tutto derivato dai dati già caricati client-side (`operationService`/store Pinia). Nessun test Rails da eseguire.

## Approccio
1. **Nuova util pura `app/frontend/utils/periodSummary.ts`** — deriva dai soli `Operation[]` già in store:
   - `spendingTypeIds(ops)`: una tipologia con almeno un addebito è di spesa (i accrediti lì sono rimborsi), come fa il backend.
   - `avgMonthlyIncome12m(ops, year, month)`: media mensile delle entrate (sign `+`, tipologie non di spesa) sui 12 mesi che terminano a (year, month) inclusi.
   - `monthVsAvgIncome(monthOps, windowOps, year, month)` → `{ incomeRef, totalSpending, over, byType }` per la barra del mese.
   - `yearVsIncome(yearOps)` → barra "anno vs entrate".
   - `monthlyLimitAvgForYear(type, year)` (port da Ruby) + `limitsVsIncome(yearOps, year)` → barra limiti di spesa; `incomeRef` = entrate dell'anno / 12.
2. **`MonthSpendingTop.vue` generalizzato**: props opzionali `year`/`month`. Senza props comportamento identico a oggi (home). Con `year`+`month` mostra solo la card del mese indicato, con `refDate` = ultimo giorno del mese per il tetto effettivo. Dati da `operationService.year(year)` (già cache nello store: nessun fetch duplicato).
3. **`MonthView.vue`**: carica anche `year - 1` (per la media 12 mesi, cache store) e aggiunge sopra filtro/tabella: `SpendingVsIncomeBar` mese-vs-media, `<MonthSpendingTop :year :month />`, card "medie giornaliere per tipologia" da `buildChartData(filteredOps).perDayBySign`.
4. **`YearView.vue`**: aggiunge `SpendingVsIncomeBar` anno-vs-entrate, barra limiti, card "mensili per tipologia" da `buildChartData(filteredOps).perMonthBySign` + saldo totale dell'anno.
5. Card di periodo (barre, top) calcolate sulle operazioni del periodo **senza** filtro tipologie (coerente con Home, dove le barre arrivano dal server ignorando il filtro); grafici e saldo rispettano il filtro tipologie (come Home).

## Devazioni rispetto alla proposta dell'issue (da segnalare nel report)
- `by_type` delle barre raggruppa per **tipologia foglia**, non per master type: `op.type` lato client non espone `master_type_id` (il backend raggruppa per master). Stesso tipo di segmento, granularità diversa.
- Barra limiti sull'anno usa come riferimento **entrate dell'anno / 12** (media stipendio del periodo visto) invece della media 12 mesi fino a oggi usata in home.
- Saldo sull'anno è il **saldo totale dell'anno** (tutte le operazioni), non il saldo-a-oggi di Home.
- La vista mese carica anche l'anno precedente (cache store) per la media 12 mesi; è l'unico caricamento extra.

## Test (TDD, Vitest locale)
- `__tests__/periodSummary.test.ts`: classificazione entrate/spese, finestra 12 mesi, `monthVsAvgIncome`, `yearVsIncome`, `monthlyLimitAvgForYear` (cambio limite infra-anno, fallback roof, roof null), `limitsVsIncome`.
- `__tests__/monthYearCards.test.ts`: mount di `MonthView` e `YearView` con `operationService` mockato e store seedato — presenza/titoli delle card, formato per mese/anno giusto, card non presenti dove non hanno senso.
- `__tests__/monthSpendingTop.test.ts`: nuovi test per le props `year`/`month` (solo card mese, label corretto); test esistenti devono restare verdi (Home invariata).
- Suite completa `npx vitest run` verde a fine storia.
