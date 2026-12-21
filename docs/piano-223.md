# Piano — issue #223: filtro conti con totali dei selezionati nella pagina conti

## Issue
#223 — Nella pagina dei conti (`AccountsList.vue`) aggiungere un filtro di selezione dei conti: con uno o più conti selezionati, i totali mostrati (totale generale e totali per tipologia) riflettono solo i selezionati; senza selezione i totali sono quelli completi. Il filtro vale solo nella pagina dei conti, non in home. Selezione lato frontend, nessuna persistenza.

## Correzione al contesto della issue
La issue dice che la pagina conti mostra già "i totali (generale e contante)": non è vero — `AccountsList.vue` oggi mostra solo la torta dei saldi e il saldo per riga, nessun totale aggregato. La story aggiunge quindi **sia** la card dei totali **sia** il filtro di selezione.

## Ambiente
- Stack docker unico; worktree `.worktrees/issue-223-filtro-totali-conti` montato su `/bilancio` (override `.worktrees/override-223.yml`), server avviato ("AVVIO SERVER RAILS" nei log).
- Branch `feature/issue-223-filtro-totali-conti` **dal branch della #222** (0518322): dipendenza reale dai `totals_by_kind` introdotti lì (deroga utente del 2026-12-20: branch dal branch precedente quando utile).
- Test: `docker compose exec web bin/rails test` e `docker compose exec web yarn test`; verificare il mount con `docker inspect` prima delle suite lunghe.

## Scelte di design
1. **Calcolo dei totali lato backend** (convenzione AGENTS.md: i totali non si ricalcolano nel frontend). Estendere `GET /accounts/summary.json` con param opzionale `account_ids` (ids separati da virgole): con il param, righe e totali (`total_balance`, `cash_balance`, `totals_by_kind`) sono calcolati solo sui conti indicati; senza param il comportamento è invariato.
2. **Param non valido**: voci non numeriche scartate; se il param è presente ma non resta nessun id valido → **422** con messaggio leggibile (coerente con `balance`, che usa 422 per `as_of` invalido).
3. **Frontend**: `accountService.summary(opts?: { account_ids?: number[] })` (argomento opzionale, i chiamanti esistenti non cambiano). In `AccountsList.vue`: una checkbox per riga; un `watch` sulla selezione ricarica il summary filtrato; una card "Totali dei conti" con il box Totale + i tre box per tipologia (stesso pattern di `AccountsOverview`, `data-testid="accounts-totals"`), che usa il summary completo quando non c'è selezione e quello filtrato quando c'è. La torta resta sul summary completo (invariata). Home invariata.
4. **Scope token invariati**: `accounts:read` copre già `summary`; il param non aggiunge azioni né scope.

## Strategia di test
- **Rails** (`test/controllers/accounts_controller_test.rb`): summary con `account_ids` restituisce righe e totali solo dei conti indicati (valori concreti, con un'operazione reale sul conto); param con voci non numeriche miste a id validi → le voci invalide sono ignorate; param tutto invalido → 422 JSON con messaggio; senza param → invariato (test esistenti della #222); 401 senza token (già coperto).
- **Vitest** (`app/frontend/__tests__/AccountsList.test.ts`): senza selezione la card totali mostra i valori del summary completo; spuntando una checkbox `summary` viene chiamato con `{ account_ids: [...] }` e la card mostra i valori filtrati; deselezionando tutto si torna ai totali completi.
- Suite complete verdi + rubocop/eslint puliti prima della PR.

## Prerequisiti
- Nessun prerequisito esterno: nessuna migrazione, nessuna dipendenza, nessun scope nuovo.
- Riuso: `Account#balance`, `kindLabel`, `ACCOUNT_KINDS`, pattern dei box totali di `AccountsOverview.vue`.
