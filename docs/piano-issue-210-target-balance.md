# Piano issue #210 — aggiustamento di saldo da nuovo saldo totale

## Cosa chiede l'issue
Nella form del trasferimento, in modalità "Aggiustamento di saldo" l'utente inserisce il
nuovo saldo totale del conto; la app calcola la differenza e registra importo/direzione.

## Ambiente
- Stack docker locale `bilanciofamiliare` (bilanciofamiliare-web-1/db-1), worktree
  `.worktrees/issue-210-target-balance-adjustment` montato su `/bilancio` via override.
- Branch `feature/issue-210-target-balance-adjustment` da `origin/master`.
- Test: `docker compose exec web bash -c 'cd /bilancio && bin/rails test <file>'`,
  `docker compose exec web yarn test` per Vitest.

## Design
Backend (calcolo autoritativo, per vincolo "logica nel backend"):
1. `GET /accounts/:id/balance.json?as_of=YYYY-MM-DD&except_transfer_id=N` →
   `{ account_id, as_of, balance }` (usa `Account#balance`). Scope API token: `accounts:read`.
2. `POST/PATCH /transfers.json` con `transfer[account_id]` + `transfer[target_balance]`:
   il controller deriva `amount = |target - balance(date, except self)|`,
   `to_account` se delta > 0, `from_account` se delta < 0; delta 0 → 422.

Frontend (`TransferForm.vue`):
- Modalità aggiustamento: campo "Nuovo saldo" (`#transfer-target-balance`) al posto di
  importo + radio entra/esce; anteprima "Differenza: ±€ x (entra/esce)" calcolata sul
  saldo restituito dall'endpoint balance alla data scelta (escludendo l'aggiustamento
  in edit); in edit il campo è precompilato con il saldo incluso l'aggiustamento.
- Submit invia `{ account_id, target_balance, date, note }`.

## Test
- Rails: transfers_controller_test (create/update da target_balance: delta +/- / zero /
  non numerico / conto mancante / nota mancante / saldo negativo non permesso / update
  esclude se stesso), accounts balance endpoint (as_of, except_transfer_id, data invalida,
  401 senza auth).
- Vitest: Transfers.test.ts — nuova UI aggiustamento, anteprima, payload, edit.
