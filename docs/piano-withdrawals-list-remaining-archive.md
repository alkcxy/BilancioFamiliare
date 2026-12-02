# Piano — issue #166: prelievi completati poco chiari in lista + archiviazione rapida

Branch: `feature/withdrawals-list-remaining-archive` da master (`0bb466a`).

## Cosa dice l'issue

- In `/withdrawals` (`WithdrawalsList.vue`) non si vede quanto resta spendibile: manca la colonna `remaining`.
- In `/withdrawals/all` (`WithdrawalsAll.vue`) aperti e completati sono mischiati: c'è un badge `speso`/`spendibile` ma non l'importo rimanente.
- Manca un pulsante per archiviare velocemente un prelievo completato (oggi si fa a mano dall'edit).

## Ambiente

Stack Docker già up (`bilancio-web-1`). Test: `docker compose exec web bin/rails test` e `docker compose exec web yarn test`.

## Approccio

1. `WithdrawalsList.vue`: nuova colonna "Rimanenti" con `currency(w.remaining)`; se `remaining <= 0` badge rosso "esaurito".
2. `WithdrawalsAll.vue`: colonna "Spendibile" mostra badge + importo rimanente; nuova colonna azioni con pulsante "Archivia" visibile solo se `w.complete && !w.archive`; click → `withdrawalService.archive(id)` (nuovo metodo, PATCH `{ withdrawal: { archive: true } }`) e riga rimossa dalla lista locale.
3. `WithdrawalShow.vue`: stesso pulsante "Archivia" quando `complete && !archive`; dopo l'archiviazione `router.push('/withdrawals/archive')`.
4. Backend: nessun cambio — `withdrawal_params` già include `:archive`, `remaining` già in `_withdrawal.json.jbuilder`. Solo test controller: PATCH con `{ archive: true }` su prelievo completato → 200 e `archive == true`.

## Strategia di test (TDD)

- Vitest nuovi: `WithdrawalsList.test.ts`, `WithdrawalsAll.test.ts` (+ caso archivia in `WithdrawalShow.test.ts`).
  - List: colonna Rimanenti renderizzata con il valore formattato; badge "esaurito" quando remaining 0.
  - All: badge speso/spendibile + remaining; pulsante Archivia solo su `complete: true`; click chiama `archive(id)` e rimuove la riga.
  - Show: pulsante Archivia solo se `complete && !archive`; click chiama archive e naviga in `/withdrawals/archive`.
- Rails: test in `withdrawals_controller_test.rb` per PATCH archive.
- Suite completa verde prima della PR.
