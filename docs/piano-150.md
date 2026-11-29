# Piano issue #150 — indicatore spese vs guadagni (barra segmentata)

## Cosa dice l'issue

Due componenti in HomeView, basati su tutte le entrate (`sign = '+'`):

1. **Ultimo mese vs stipendio medio 12 mesi**: media entrate rolling ultimi 12
   mesi (somma / 12) come riferimento 100%; spesa dell'ultimo mese completo
   (`sign = '-'`) confrontata con essa → verdetto "sforato".
2. **Anno in corso**: spesa YTD vs guadagni YTD dell'anno corrente.

UI: barra orizzontale a segmenti colorati per categoria (`Type`), lunghezza
proporzionale al costo; 100% = guadagni di riferimento (marcato); i costi
possono superare il 100% e la barra cresce oltre il marker.

## Ambiente

Docker stack; test backend `bin/rails test`, frontend `yarn test` (Vitest).

## Implementazione

- Backend: `GET /operations/spending_vs_income.json` →
  `Operation.spending_vs_income` (app/models/operation.rb) +
  action in OperationsController + route collection.
- Frontend: `SpendingVsIncomeBar.vue` (segmenti %, marker 100%, colori stabili
  via hash del nome, classe `over`), service `operationService.spendingVsIncome()`,
  due istanze in `HomeView.vue`.

## Test

- Backend: 2 nuovi test in operations_controller_test.rb (calcoli con
  `travel_to`, 401 senza token) — red prima (route mancante), poi green.
  Suite: 200 test verdi.
- Frontend: `SpendingVsIncomeBar.test.ts` (4 test: larghezze %, marker 100%,
  classe over, colore stabile) — red prima, poi green. Suite: 154 test verdi.

## Note / decisioni

- Aggregazione famiglia intera (come gli altri endpoint operations, nessun
  filtro per user).
- `Withdrawal` esclusi (modello separato, non contato nelle spese).
- Finestra 12 mesi rolling: `date >= today - 12.months`, divisore fisso 12.
- `incomeRef = 0` → barra vuota, stato neutro (no divisione per zero).
