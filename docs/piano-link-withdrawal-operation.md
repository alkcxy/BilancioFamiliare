# Piano: collegare operazioni ai prelievi (issue #3)

> **Rework (many-to-many):** la prima versione usava `operations.withdrawal_id`
> (FK singola). La semantica decisa dall'utente è che un'operazione può essere
> finanziata da PIÙ prelievi: tabella ponte `operation_withdrawals`, validazione
> "somma dei `remaining_amount` dei prelievi selezionati >= amount dell'operazione".
> Il flag `complete` resta manuale.

## Cosa dice l'issue

"Bind spending to cash withdrawals or an ATM payment" — body: "Currently withdrawals
and operations aren't linked to each other". Il body è scarno: lo scope sotto è
quello minimo ragionevole emerso dall'analisi del codice.

## Scope proposto (assunzioni documentate)

1. **Schema**: `operations.withdrawal_id` (bigint, nullable, FK -> `withdrawals`,
   indice). Nullable perché il collegamento è opzionale; `dependent: :nullify` lato
   modello così l'eliminazione di un prelievo non cancella lo storico operazioni.
2. **Vincolo di coerenza**: un'operazione può essere collegata solo a un prelievo
   dello **stesso utente** (validazione nel modello `Operation`). Il controller non
   fa scoping per utente sulle opérations esistenti, quindi il vincolo sul link evita
   riferimenti cross-user.
3. **Backend API**:
   - `operation_params` accetta `:withdrawal_id` (create/update; `null` scollega).
   - `_operation.json.jbuilder` espone `withdrawal_id` e, se presente, un oggetto
     `withdrawal` con `id`, `date`, `amount`.
   - `_withdrawal.json.jbuilder` espone la lista delle operazioni collegate
     (`id`, `date`, `sign`, `amount`, `note`); i controller aggiungono
     `includes(:operations)` per evitare N+1.
4. **Frontend** (solo `app/frontend/`):
   - `types/index.ts`: `Operation.withdrawal_id?`, `Operation.withdrawal?`,
     `Withdrawal.operations?`.
   - `operationService`: `OperationPayload.withdrawal_id?: number | null`.
   - `OperationForm.vue`: select "Prelievo" visibile solo per segno `-` (spesa),
     popolata con i prelievi aperti (`withdrawalService.getList()`), con opzione
     "Nessuno"; in edit precompilata da `op.withdrawal_id`; il payload invia
     sempre `withdrawal_id` (null quando non selezionato).
   - `OperationShow.vue`: mostra link al prelievo collegato.
   - `WithdrawalShow.vue`: elenco delle operazioni collegate con link.
   - Nessuna modifica ai form/liste dei prelievi oltre alla show: il link si crea
     dal form operazione (direzione naturale "spesa -> prelievo che l'ha finanziata").
5. **Non in scope**: import CSV/bulk/extract (i prelievi restano un `kind`
   separato), `check_duplicates`, ActionCable (i payload broadcast usano
   `as_json` e includeranno `withdrawal_id` di default, ma la vista partial non
   è usata lì: non serve modifiche ai canali).

## Ambiente

- Frontend: test locali con `npm ci` (fatto) + `npx vitest run` — 23 file / 217 test
  verdi in baseline.
- Backend: **nessun Ruby in locale** — migrazione e test Rails scritti ma **da
  verificare su Docker** dal main agent (`bin/rails db:migrate` + `bin/rails test`).
  `db/schema.rb` aggiornato a mano coerentemente con la migrazione.

## Strategia di test

- **Vitest (eseguiti in locale, TDD red-green)**:
  - `OperationForm.test.ts`: select prelievo presente solo con segno `-`, payload
    con `withdrawal_id`, scollegamento con `null`, precompilazione in edit.
  - `WithdrawalShow.test.ts` (nuovo): elenco operazioni collegate renderizzato.
  - `OperationShow.test.ts` (nuovo): link al prelievo mostrato quando presente.
- **Rails (da verificare su Docker)**:
  - `test/models/operation_test.rb`: `belongs_to :withdrawal` opzionale, validazione
    stesso utente.
  - `test/models/withdrawal_test.rb`: `has_many :operations`, `dependent: :nullify`.
  - `test/controllers/operations_controller_test.rb`: create/update con
    `withdrawal_id`, 422 con prelievo di altro utente, JSON show con `withdrawal`.
  - Fixture `operations.yml` con `withdrawal_id` su un record.

## File previsti

- `db/migrate/20261202000000_add_withdrawal_to_operations.rb`
- `db/schema.rb`
- `app/models/operation.rb`, `app/models/withdrawal.rb`
- `app/controllers/operations_controller.rb`, `app/controllers/withdrawals_controller.rb`
- `app/views/operations/_operation.json.jbuilder`, `app/views/withdrawals/_withdrawal.json.jbuilder`
- `test/models/operation_test.rb`, `test/models/withdrawal_test.rb`,
  `test/controllers/operations_controller_test.rb`, `test/fixtures/operations.yml`
- `app/frontend/types/index.ts`, `app/frontend/services/operationService.ts`,
  `app/frontend/views/operations/OperationForm.vue`,
  `app/frontend/views/operations/OperationShow.vue`,
  `app/frontend/views/withdrawals/WithdrawalShow.vue`
- `app/frontend/__tests__/OperationForm.test.ts`,
  `app/frontend/__tests__/WithdrawalShow.test.ts`,
  `app/frontend/__tests__/OperationShow.test.ts`
