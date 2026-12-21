# Piano — issue #224: pagina flussi di cassa grafici tra conti e in/out per conto

## Issue
#224 — Nuova pagina con rappresentazioni grafiche dei flussi di cassa: (a) trasferimenti tra conti aggregati per coppia (da → a) in un periodo selezionabile; (b) totali in entrata/uscita per conto nel periodo (operazioni con segno +/- più trasferimenti in ingresso/uscita). Endpoint backend dedicato che calcola gli aggregati; visualizzazione con i componenti grafici esistenti; test Rails e Vitest.

## Ambiente
- Stack docker unico; worktree `.worktrees/issue-224-flussi-cassa` montato su `/bilancio` (override `.worktrees/override-224.yml`).
- Branch `feature/issue-224-flussi-cassa` **da master** (50aa3f4): nessuna dipendenza dal codice delle #222/#223 (pagina e endpoint nuovi, file per lo più nuovi).
- Test: `docker compose exec web bin/rails test` e `yarn test`; verificare il mount con `docker inspect` prima delle suite lunghe.

## Scelte di design
1. **Endpoint**: `GET /accounts/flows.json?year=YYYY&month=M` in `AccountsController#flows` (collection route). `year` default anno corrente; `month` opzionale (assente = anno intero); param non validi → 422 JSON (coerente con `balance`).
   - Precedente per lo scope: `movements` (operazioni + trasferimenti per conto) è mappato ad `accounts:read`; `flows` viene mappato ad **`accounts:read`** in `API_TOKEN_ACTION_SCOPES`, con test Rails 403 senza scope / 200 con scope, e riga aggiornata in `docs/api-operations.md`. Nessuno scope nuovo.
2. **Response**:
   - `between_accounts`: solo trasferimenti con **entrambe** le sponde presenti (gli adjustment con una sponda nil sono denaro che entra/esce dal perimetro, non flussi "tra conti"), aggregati per coppia ordinata (from → to): ogni trasferimento contato **una sola volta**; coppie in direzioni opposte sono righe separate.
   - `per_account`: per ogni conto esistente, `in` = operazioni segno `+` + trasferimenti in ingresso (inclusi adjustment con to_account = conto), `out` = operazioni segno `-` + trasferimenti in uscita (inclusi adjustment con from_account = conto), nel periodo. Operazioni senza conto escluse.
3. **Periodo nel frontend**: select locali `anno` / `mese` (con opzione "Intero anno"). **Deviazione dalla issue**: `FilterYears.vue` non è riusabile come selettore di periodo (emette un insieme di anni per filtrare i grafici, non un singolo periodo); si usano select locali, più semplici e testabili.
4. **Grafici** (componenti esistenti, nessuna nuova dipendenza):
   - per conto: `BarChart.vue` con due dataset (Entrate / Uscite) per conto;
   - tra conti: `BarChart.vue` con etichette "Da → A" e dataset unico Importi, più una tabella delle coppie sotto il grafico (valori precisi e accessibili). Chart.js non fa Sankey senza una libreria aggiuntiva: la vista a barre per coppia è la rappresentazione onesta con i componenti in_repo.
5. **Routing e menu**: rotta `/accounts/flows` (prima di `/accounts/:id` per sicurezza) e voce "Flussi di cassa" nel dropdown Conti di `App.vue`.
6. **Servizio**: `accountService.flows({ year, month? })`.

## Strategia di test
- **Rails** (`test/controllers/accounts_controller_test.rb`): between aggregato per coppia (stessa coppia sommata, direzione opposta separata, un trasferimento contato una volta); adjustment esclusi da between ma contati in per_account; in/out per conto con operazioni e trasferimenti; filtro periodo (mese vs anno intero, esclusi i movimenti fuori periodo); param non validi → 422 JSON; 401 senza token; token API senza scope `accounts:read` → 403, con scope → 200.
- **Vitest** (nuovo `app/frontend/__tests__/AccountFlows.test.ts`): rendering dei due grafici e della tabella dalla response; ricarica al cambio di anno/mese (servizio chiamato con i nuovi param); stato di errore.
- Suite complete verdi + rubocop/eslint puliti prima della PR.

## Prerequisiti
- Nessun prerequisito esterno: nessuna migrazione, nessuna dipendenza nuova, nessuno scope nuovo.
- Riuso: `BarChart.vue`, `euroChart.ts`, pattern delle viste esistenti (stati di caricamento/errore), `kindLabel`.

## Revisione design (2026-12-21, richiesta utente)

L'utente ha chiesto le frecce invece delle barre: «frecce più o meno grandi che
escono e entrano nei conti». Il backend non cambia; la visualizzazione ora è:
- nuovo componente `FlowDiagram.vue` (SVG puro, nessuna dipendenza): conti come
  nodi su un anello, trasferimenti tra conti come archi curvi blu con spessore
  proporzionale all'importo e punta della freccia (marker che scala con lo
  stroke), entrate/uscite per conto come frecce radiali verdi/rosse;
- tooltip `<title>` con gli importi esatti su ogni freccia; legenda sotto;
- la tabella delle coppie resta per i valori precisi;
- test Vitest asseriscono nodi, frecce e proporzionalità degli spessori.
