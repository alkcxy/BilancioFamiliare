# Piano — issue #222: totali dei conti per tipologia in home

## Issue
#222 — Estendere `GET /accounts/summary.json` perché restituisca i totali raggruppati per `kind` (bank / cash / investment) e mostrarli in home. Criteri di accettazione: il JSON include i totali per tipologia; la home mostra i tre totali con etichetta leggibile (`kindLabel`); il totale generale resta uguale alla somma dei tre totali; test Rails e Vitest.

## Ambiente
- Stack docker unico del progetto (`bilanciofamiliare`, web + db attivi). Worktree `.worktrees/issue-222-home-totali-tipologia` montato su `/bilancio` tramite override `.worktrees/override-222.yml`.
- Branch `feature/issue-222-home-totali-tipologia` da master 50aa3f4 (allineato a origin/master).
- Test backend: `docker compose exec web bin/rails test`. Test frontend: `docker compose exec web yarn test`. Prima di suite lunghe verificare il mount con `docker inspect bilanciofamiliare-web-1`.

## Verifiche eseguite sul codice
- `AccountsController#summary` (app/controllers/accounts_controller.rb): costruisce `@rows` (account + balance + last_activity), `@total_balance` (somma dei balance), `@cash_balance` (balance del **primo** conto cash trovato, 0 se assente).
- `app/views/accounts/summary.json.jbuilder`: espone `accounts[]`, `total_balance`, `cash_balance`.
- Frontend: `AccountSummary` in `app/frontend/types/index.ts` (accounts, total_balance, cash_balance); `accountService.summary()` fa GET `/accounts/summary.json`; `HomeView.vue` passa il summary ad `AccountsOverview.vue` e lo ricarica sui broadcast ActionCable; `kindLabel` in `app/frontend/utils/format.ts` (💵 Contanti / 🏦 Banca / 📈 Investimento).
- `cash_balance` è usato solo in `AccountsOverview.vue` (oltre al tipo).
- Scope API token: `summary` è già mappato ad `accounts:read` (issue #213); aggiungere campi alla response non cambia gli scope. `docs/api-operations.md` elenca solo gli endpoint: nessuna modifica necessaria.
- Test esistenti da estendere: `test/controllers/accounts_controller_test.rb` (test su summary), `app/frontend/__tests__/AccountsOverview.test.ts`.

## Approccio
1. **Backend** — `AccountsController#summary`: raggruppare `@rows` per `kind` e calcolare `@totals_by_kind` con le tre chiavi `bank`, `cash`, `investment` (somma dei balance per kind, 0 se quel kind è assente). La logica di calcolo resta nel backend, come da convenzione di progetto.
2. **Jbuilder** — `summary.json.jbuilder`: aggiungere `json.totals_by_kind` con le tre chiavi sempre presenti. `total_balance` e `cash_balance` restano invariati (backward compat).
3. **Tipo frontend** — `AccountSummary` in `types/index.ts` guadagna `totals_by_kind` con le tre chiavi numeriche.
4. **Componente** — `AccountsOverview.vue`: i tre totali per tipologia (etichette da `kindLabel`) in una nuova riga con `data-testid="kind-totals"`. **Decisione UI (deviazione dal piano iniziale)**: i tre box per tipologia **sostituiscono** il box "Contante" esistente, che mostrerebbe lo stesso valore del box 💵 Contanti; `cash_balance` resta nel JSON per backward compat ma non è più renderizzato. Da segnalare nel body della PR.
5. **Nota su `cash_balance`**: oggi è il balance del primo conto cash; `totals_by_kind.cash` sarà la somma di **tutti** i conti cash. Con un solo wallet cash (caso attuale) i due valori coincidono. Si mantiene `cash_balance` com'è per non cambiare il comportamento esistente; la differenza va segnalata nel body della PR.

## Strategia di test
- **Rails** (`test/controllers/accounts_controller_test.rb`): summary restituisce `totals_by_kind` con le somme corrette per kind (conti bank/cash/investment creati nel test); le tre chiavi sono sempre presenti anche a 0; `total_balance` è uguale alla somma dei tre totali.
- **Vitest** (`app/frontend/__tests__/AccountsOverview.test.ts`): il componente mostra i tre totali per tipologia con le etichette di `kindLabel`; caso con totale di un kind a 0.
- Suite complete (`bin/rails test` e `yarn test`) verdi prima dell'apertura della PR.

## Prerequisiti
- Nessun prerequisito esterno: nessuna nuova dipendenza, nessuna migrazione, nessun nuovo scope token.
- Riuso: `Account#balance`, `kindLabel`, `AccountsOverview.vue` e il flusso di refresh ActionCable esistenti.
