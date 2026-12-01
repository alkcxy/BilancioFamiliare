# Piano — issue #18: shortcuts for frequent operations

## Issue
#18 — "Create shortcuts for frequent operations" (label: enhancement). Il body dell'issue è vuoto.

## Indagine sul codice (cosa esiste già)
- Scorciatoie "+" primitive già presenti, tutte verso `/operations/new` con query param:
  - `TableMonth.vue`: "+" per tipo → `?type_id=&sign=`
  - `OperationShow.vue`: "+" → `?type_id=&sign=&user_id=`
  - `App.vue`: "+" flottante globale → `/operations/new`
- `OperationForm.vue` in create legge solo `type_id`, `user_id`, `sign` da query: **amount e note non vengono pre-compilati**.
- Non esiste alcuna nozione di "operazioni frequenti" (nessun match per frequent/shortcut nel codice).

## Assunzione di scope (body issue vuoto)
"Operazioni frequenti" = i template di operazione che l'utente ricrea più spesso (stessa combinazione segno/tipo/utente/importo/nota). Scope minimo ragionevole, solo frontend, nessun endpoint nuovo:
1. Util pura `app/frontend/utils/frequentOperations.ts`: raggruppa le operazioni per chiave `sign|type_id|user_id|amount|nota` (nota trimmata), conta le occorrenze, restituisce le top N (count desc, poi data più recente desc) con il route location `/operations/new` già pronto in `query`.
2. Componente `app/frontend/components/FrequentOperations.vue`: card "Operazioni frequenti" in `HomeView.vue` (sotto `MonthSpendingTop`), usa `operationService.year(anno corrente)` (già in cache nello store Pinia grazie a MonthSpendingTop → nessuna richiesta extra), mostra le top 5 come chip cliccabili.
3. `OperationForm.vue`: in create accetta anche `amount` (numero finito > 0) e `note` dai query param, così le scorciatoie pre-compilano il form al completo.
4. `OperationShow.vue`: il "+" esistente diventa una vera scorciatoia "duplica questa operazione" aggiungendo `amount` e `note` alla query.

## Ambiente
- Test frontend in locale con Vitest (`npm ci` già eseguito nel worktree, node v26). Backend non toccato → nessun test Rails; nessuna voce "da verificare su Docker" oltre allo smoke manuale del flusso.
- Nessuna nuova dipendenza: si riusa Vue Router + Pinia store esistente.

## Strategia di test (automatica)
- `app/frontend/__tests__/frequentOperations.test.ts` (nuovo): grouping per chiave, ordinamento count desc / recency desc, limite, normalizzazione nota, shape della query di shortcut.
- `app/frontend/__tests__/FrequentOperations.test.ts` (nuovo): componente con `operationService.year` mockato — ordine chip, prop `to` dei router-link, stati empty/errore.
- `app/frontend/__tests__/OperationForm.test.ts` (esteso): pre-fill da query di `amount` e `note` in create (mock vue-router reso mutabile per test).
- Suite completa: `npx vitest run`.

## File toccati
- nuovi: `app/frontend/utils/frequentOperations.ts`, `app/frontend/components/FrequentOperations.vue`, 2 file di test
- modificati: `app/frontend/views/HomeView.vue`, `app/frontend/views/operations/OperationForm.vue`, `app/frontend/views/operations/OperationShow.vue`, `app/frontend/__tests__/OperationForm.test.ts`
