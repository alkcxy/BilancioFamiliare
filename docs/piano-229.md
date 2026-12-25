# Piano — issue #229: modello movimento unico (operations + transfers) e migrazioni

## Issue
#229 — Trasferimenti periodici + valutazione design unificazione Operation/Transfer. Decisioni prese nella discussione (2026-12-22): UX distinta (form, liste e viste separate per trasferimenti e operazioni) ma tecnicamente stessa entità; nei movimenti si indicano sempre conto di uscita e conto di entrata, lato nullo = entrata/uscita esterna oppure aggiustamento di cassa; categoria opzionale (qualsiasi categoria con limite) che determina il conteggio nelle statistiche dei limiti; gli storni sottraggono ai costi; ricorrenza in parità tra operazioni e trasferimenti. Questo documento scrive il nuovo modello e il piano di migrazione con i due vincoli dell'utente: **mantenere tutto lo storico** e **il saldo di un conto calcolato dalla sua data di apertura, come oggi**.

## Ambiente
- Worktree `.worktrees/issue-229-movimento-unico`, branch `feature/issue-229-movimento-unico` da master (820a2fb, allineato a origin/master).
- Per questo documento solo lettura di codice e schema; all'inizio dell'implementazione il worktree va montato sullo stack docker unico con un override yml sul modello degli esistenti (`override-224.yml` & co.).
- Suite di riferimento: `docker compose exec web bin/rails test` (425 test) e `yarn test` (348 test Vitest).

## Stato attuale verificato (schema e codice)
- `operations`: note (text, nullable), sign, amount(12,2), type_id NOT NULL, user_id, date, year/month/day, raw_note, account_id nullable, source_operation_id nullable (indice univoco `[source_operation_id, date]`); FK verso accounts/types/users; **nessun indice su date**.
- `transfers`: from_account_id/to_account_id nullable, amount, date, year/month/day, user_id, note; FK verso accounts (from/to) e users; indice su date; **nessuna type_id, nessuna ricorrenza**.
- `recurrence_rules`: operation_id NOT NULL con indice univoco, FK verso operations, rule json, active. `RecurrenceRule belongs_to :operation`.
- `accounts`: kind (bank/cash/investment), allow_negative, opening_balance, opening_date.
- `Account#balance(as_of)`: se `as_of < opening_date` ritorna opening_balance; altrimenti opening_balance + operations in `[opening_date, as_of]` (con segno) + transfers in − transfers out nello stesso window. **I movimenti precedenti alla opening_date non contano nel saldo.**
- Nulla referenzia `transfers.id` via FK; `recurrence_rules` referenzia solo operations.
- Su prod esistono operations orfane di conto (account_id NULL) e operations datate prima della opening_date del conto: oggi sono grandfathered (validazioni solo su create) e il saldo le ignora via window.

## Nuovo modello (tabella `movements`)
Colonne:
- `id` bigint PK
- `from_account_id` bigint NULL — conto di uscita; NULL = entrata da fuori o aggiustamento in entrata
- `to_account_id` bigint NULL — conto di entrata; NULL = uscita verso fuori o aggiustamento in uscita
- `amount` decimal(12,2) NOT NULL, > 0
- `date` NOT NULL + `year`/`month`/`day` NOT NULL (normalizzati in before_save come oggi)
- `type_id` bigint NULL — categoria; presente = conteggia in statistiche/limiti; assente = aggiustamento/neutro
- `user_id` NOT NULL, `note` text NULL, `raw_note` text NULL
- `source_movement_id` bigint NULL (occorrenze realized; indice univoco `[source_movement_id, date]` come oggi)
- created_at/updated_at

Indici: from_account_id, to_account_id, type_id, user_id, year, month, **date** (oggi manca su operations), `[source_movement_id, date]` univoco.

Validazioni (riuso di quelle esistenti, unificate):
- amount > 0, date e user presenti;
- almeno uno tra from_account_id, to_account_id, type_id valorizzato (copre le operations storiche orfane di conto: entrambi i lati NULL ma categoria presente);
- from_account_id ≠ to_account_id quando entrambi presenti;
- saldo del conto di uscita non negativo alla data del movimento (unless allow_negative), riusando `balance(date)`;
- conto aperto alla data del movimento, su create, **per tutti i movimenti** (le righe storiche datate prima dell'apertura restano grandfathered).

Kind derivato (nessuna colonna, proprietà del movimento):
- from e to presenti → **trasferimento** (UX "trasferimento");
- un lato NULL + type_id presente → **operazione** (entrata se from NULL, uscita se to NULL);
- un lato NULL + type_id assente → **aggiustamento**;
- entrambi NULL + type_id presente → operazione legacy orfana di conto (conta nelle statistiche per categoria, non tocca saldi — come oggi);
- entrambi NULL + type_id assente → non ammesso.

Ricorrenza: concern `Repeatable` su `Movement` per tutti i movimenti (parità richiesta); `recurrence_rules.operation_id` → rinominato `movement_id` con FK verso movements; la logica planned/materialize/realize/suppress si sposta da Operation a Movement.

## Invariante del saldo (da preservare)
Nuova formula, equivalente a quella attuale:
```
balance(as_of) = opening_balance                                                   se as_of < opening_date
               = opening_balance
                 + SUM(amount) movements con to_account_id = conto AND date IN [opening_date, as_of]
                 − SUM(amount) movements con from_account_id = conto AND date IN [opening_date, as_of]
```
Il window `[opening_date, as_of]` su **entrambi** i lati preserva l'invariante: i movimenti precedenti alla opening_date del conto non contano nel saldo, esattamente come oggi. `opening_balance` resta il saldo alla opening_date. Le validazioni di non-negatività riusano `balance(date)` con lo stesso window.

## Piano di migrazione (preservazione dello storico)
Vincoli del repo: mai modificare migration mergiate su master; solo migration nuove; strong_migrations attivo; schema.rb committato; `bin/check-migrations` in CI.

1. **Migration A — creazione**: `create_table movements` con colonne e indici sopra. Safe per strong_migrations.
2. **Migration B — copia dati via SQL `INSERT ... SELECT`** (non ActiveRecord: le righe legacy violerebbero le validazioni nuove — note vuote, conti non aperti alla data, saldi storici negativi):
   - da `operations` (gli id sono **preservati**, insert con id esplicito):
     - `from_account_id = CASE sign WHEN '-' THEN account_id ELSE NULL END`
     - `to_account_id = CASE sign WHEN '+' THEN account_id ELSE NULL END`
     - type_id, note, raw_note, user_id, date, year/month/day, created_at/updated_at copiati tali e quali; `source_operation_id` → `source_movement_id` **senza rimappatura** (gli id delle operations sono preservati);
   - da `transfers` (id **shiftati**: `new_id = max(operations.id) + transfers.id`, formula documentata nella migration così è auditabile e reversibile; nulla referenzia transfers.id via FK, quindi è sicuro):
     - from_account_id, to_account_id, amount, date, year/month/day, user_id, note copiati; `type_id = NULL`;
   - `ALTER TABLE movements AUTO_INCREMENT = <max id inserito + 1>`.
3. **Migration C — ricorrenza**: drop della FK `recurrence_rules → operations`, rename `operation_id` → `movement_id`, nuova FK verso `movements`. I valori restano validi perché gli id delle operations sono preservati. Se strong_migrations blocca il rename, fare in passi separati (add colonna nuova, backfill, drop della vecchia in release successiva).
4. **Cutover del codice** (la PR grossa): model `Movement`, controller/rotte, `API_TOKEN_ACTION_SCOPES` + `ApiToken::SCOPES` + checkbox in `ApiTokensView.vue`, tool MCP, `docs/api-operations.md`, frontend. Proposal UX: due form e due liste distinte che parlano allo stesso modello/endpoint; i tool MCP `add_operation`/`add_transfer` possono restare come wrapper dello stesso modello.
5. **Migration D — drop delle vecchie tabelle** (`operations`, `transfers`) **in una release successiva**, dopo che il nuovo modello è stabile in prod: migration separata, con `safety_assured` solo dopo verifica su staging.
6. **Backfill `type_id`** sugli ex-trasferimenti: opzionale e manuale, solo dove voluto (es. movimenti verso investimenti con limiti). Non automatico.

## Verifiche di parità (sul DB di dev/test, prima del via libera)
- Per ogni conto: `balance(as_of)` prima/dopo identico su un insieme di date (opening_date, fini mese, oggi).
- Output di `period_savings`, `spending_by_type`, `net_spending`, `spending_limit_status` identici prima/dopo per gli anni presenti.
- Conteggi: `movements.count = operations.count + transfers.count`; `SUM(amount)` per anno identico; nessuna riga persa.
- Occorrenze pianificate identiche per i master ricorrenti (`occurrence_dates` prima/dopo); flusso realize/suppress funzionante sui master migrati.

## Decisioni prese (2026-12-22)
1. **Costo/storno derivato dalla direzione**, nessun campo nuovo: `to_account_id` nullo (uscita verso fuori) = costo; `from_account_id` nullo (entrata da fuori) = entrata; verso un conto di kind `investment` = costo (accumulo); da un conto `investment` = storno (disinvestimento). Gli storni sottraggono ai costi.
2. **Conteggio nei limiti solo per i movimenti con categoria che escono dal perimetro spendibile** (verso fuori o verso conti `investment`): i trasferimenti banca↔contanti con categoria restano solo informativi, così il doppio conteggio è evitato per costruzione.
3. **Planned**: tutte le occorrenze pianificate dei movimenti ricorrenti contano nei planned, anche senza categoria.
4. **Note opzionale ovunque** (modello e form): lo storico con note vuote resta valido.
5. **Validazione "conto aperto alla data" su create per tutti i movimenti**; le righe storiche restano grandfathered.
6. **Naming**: tabella `movements`, model `Movement`.

Nessun punto aperto residuo: il piano è pronto per l'implementazione.

## Strategia di test
- **Rails**: validazioni del nuovo model (tutti i kind derivato, orfani legacy, from=to, saldo negativo); window del saldo (movimenti prima/dopo opening_date); mapping della migrazione su fixture che coprono: operation `-`/`+`, orfana di conto, datata prima dell'apertura, transfer con entrambe le sponde, adjustment, master ricorrente con figli realized.
- **Parità**: query di confronto prima/dopo sul DB di dev/test (sezione sopra).
- **Vitest**: form e liste ancora distinte lato utente; stesso store/endpoint sottostante.
- **CI**: migration-guard + migrate-from-scratch schema diff verdi; suite Rails e Vitest complete verdi; rubocop/eslint puliti.

## Prerequisiti
- DB di dev/test con lo storico già presente (verificato 2026-12-22: 11.703 operations, 18 transfers, 5 accounts): le verifiche di parità si eseguono su quel DB prima/dopo la migrazione, senza dump di prod. Ricorrenze presenti su dev (inserite dall'utente il 2026-12-22): 3 master che coprono tutti i tipi — #12213 mensile (tipo 3) dal 2027-01-08 con last_date 2027-12-31 e 2 date soppresse, #12214 ogni 4 settimane (tipo 2) dal 2026-12-23 con last_date e 1 data soppressa, #12215 ogni 5 giorni (tipo 1) dal 2026-12-23 con last_date 2027-01-23. Realized=0: la rimappatura di source_operation_id si verifica confermando un'occorrenza pianificata (azione realize) o con fixture dedicate.
- Decisione sui punti aperti sopra prima di scrivere codice.
- Nessuna gem nuova, nessuno scope nuovo previsto (riuso degli scope esistenti mappati sulle nuove rotte).

## Stato implementazione (2026-12-23)
- **Slice 1 fatto e committato** (916424b): migrazione A (tabella `movements`) + migrazione B (copia SQL con `safety_assured`, motivazione in commento: SELECT non-locking sulle legacy, INSERT solo sulla nuova tabella). Eseguite sul DB di dev.
- **Parità verificata su dev** con `tmp/parity_check.rb` (gitignorato): PARITY OK — conteggi 11.708 operations + 18 transfers = 11.726 movements; mapping campo-per-campo 0 mismatch in entrambi i versi; nessun movement orfano; somme per anno identiche; saldi per conto identici (legacy `Account#balance` vs SQL su movements) a opening_date, 2026-12-31 e oggi per tutti i 5 conti. 5 master ricorrenti ancora su tabella legacy (repoint a migration C col cutover).
- **Slice 2 fatto e committato** (fc56a8e): model `Movement` con validazioni (almeno un lato o categoria, conti diversi, saldo del conto di uscita non negativo, conti aperti alla data in creazione), kind derivato (transfer/operation/adjustment) e `Movement.balance_for`. Test: 15 runs verdi; suite Rails completa 528 runs 0 failure; rubocop pulito. Su dev `balance_for` coincide con `Account#balance` legacy su tutti i 5 conti e 3 date ciascuno. Repeatable NON ancora incluso in Movement: arriva col cutover insieme alla migration C (repoint di recurrence_rules), perche la has_one punterebbe a una colonna movement_id inesistente.
- **Test della migrazione aggiunti** (d722dd0): la SQL di copia e nel servizio `LegacyMovementCopy` (chiamato dalla migrazione B e dai test). Test: mapping del segno, operations orfane, raw_note e source preservati, shift degli id dei transfers, struttura della tabella, id successivi alla copia. Rossi visti prima (4 errori), poi verdi. Verificato su dev con rollback, re-migrate e parità OK. Suite Rails completa: 533 runs 0 failure.
- **Migration C fatta e committata**: la FK di recurrence_rules passa da operations a movements senza rinominare la colonna operation_id (gli id delle operations sono preservati in movements). Eseguita su dev: i 5 master legacy leggono ancora le regole. Caveat verificato su dev: finche il cutover non arriva, il codice legacy non puo creare nuove ricorrenze (FK rifiuta gli id non copiati, rollback pulito). Da avvisare l'utente di non creare nuove ricorrenze su dev finche il cutover non e deployato.
- Prossimo slice (il grosso): cutover. `Account#balance` passa a delegare a `Movement.balance_for`; controller, rotte, scope API token, tool MCP e frontend passano a Movement; Repeatable su Movement con materialize generalizzato. Drop delle tabelle legacy in release successiva.
- **Model Movement completato** (fc56a8e, b4450c2, 2de6331): reader facciata (`sign`, `account`, `account_id` derivati), `signed_amount` con la precedenza decisa (orfane → segno legacy; from nullo → entrata; from investment → storno; to nullo → costo; to investment → costo; interno → 0), `spending_type_ids` (categorie con almeno un movimento in direzione costo), ricorrenza in parità con le operations (Repeatable incluso, `materialize_due!`, `planned_occurrences`, `planned_entry`, `planned_spending`, `planned_by_type`, `planned_of_kind`, `in_month`, `future_period?`, `realized_occurrence_keys`, broadcast su channel "operations" con la stessa forma JSON). Migration D: la FK di recurrence_rules viene rimossa durante il cutover (gli id legacy si sovrappongono allo spazio id di movements); verrà riaggiunta verso movements nella release che droppa le tabelle legacy. Test: movement_test, movement_recurrence_test, legacy_movement_copy_test verdi.
- **Statistiche su Movement** (concern `MovementStatistics`, questo commit): `stats_scope`, `net_spending`, `spending_by_type`, `spending_by_type_detail`, `period_savings`, `sum_expenses_by_type`, metodo limite (`limit_entries`, `effective_monthly_limit`, `monthly_limit_avg_for_year`, `yearly_limit`, `limits_vs_income`, `period_limits`). Test di parità contro le implementazioni legacy su dati copiati (`movement_statistics_test.rb`, 17 runs): spending_type_ids, net_spending, spending_by_type, period_savings, sum_expenses_by_type e metodi limite coincidono; test di direzione separati (interno banca-contanti = 0, verso investment = costo, da investment = storno, lati nulli, adjustment senza categoria esclusi, orfani con segno legacy).
- **Finding tecnico**: le somme raggruppate non possono passare la CASE lunga ad ActiveRecord `sum` — l'alias di colonna generato supera il limite di 256 caratteri di MySQL e il valore viene riletto come nil (le somme non raggruppate sono lette posizionalmente e funzionano). `signed_sums_grouped` avvolge la relation in una tabella derivata con alias corto. Anche lo scope `by_month` serve a `period_savings`.
- **Finding/test DB**: i runner `RAILS_ENV=test` committano fuori transazione e inquinano il DB di test (errori "è già associato" = record_invalid, la traduzione custom nasconde l'errore reale). `tmp/test_db_truncate.rb` (gitignorato) svuota tutte le tabelle tranne schema_migrations/ar_internal_metadata; i fixture si ricarica da soli a ogni run.
- Prossimi slice: (a) `Account#balance` delega a `Movement.balance_for` + has_many movements su Account (FK blocca il destroy del conto); (b) resto delle statistiche (period_summary, spending_vs_income, chart_data, forecast, spending_limit_status, income_by_user, period_spending_top, cache_stamp, scope by_month_and_sign/tot_operations_per_type_per_year); (c) controller operations/transfers come facciate su Movement con scope di kind, JSON invariato; (d) scope API token e tool MCP; (e) verifica frontend/vitest; (f) suite complete, review, PR pronta.

## Cutover completo (2026-12-23, in corso)
- **Statistiche portate** (cab313c): period_summary, spending_vs_income, forecast_12m, chart_data, spending_limit_status, period_spending_top, income_by_user, avg_monthly_income_12m, year_income_ref in `MovementStatistics`, con direzione derivata dai lati. Verificata la parità completa contro le implementazioni legacy su dati copiati (12 test dedicated, tutti verdi, poi convertiti in test di regressione a valori attesi calcolati a mano in `movement_statistics_regression_test.rb` quando i model legacy sono stati eliminati).
- **Cutover dei controller**: operations_controller e transfers_controller sono facciate su Movement (scope `Movement.operations` / `Movement.transfers`); i param sign+account_id delle operations mappano sui lati (segno "-" esce dal conto, "+" entra, conto vuoto = orfano con sign memorizzato). JSON invariato per il frontend (reader facciata + `Movement.facade_json` per i broadcast). accounts_controller (flows, movements, balance, destroy), types_controller, application_controller, categorization_history, API v1, OperationInput, CompactJson e i 6 tool MCP operations/transfers passa a Movement.
- **Account**: `balance` delega a `Movement.balance_for`; `last_activity_map` su movements; destroy con `persist_direction_before_nullify` (prepend) che persiste il sign derivato prima del nullify dei lati, cosi' i movimenti con un solo lato diventano orfani senza perdere la direzione.
- **Type**: destroy elimina i movimenti di kind operation con quella categoria (parità legacy) e azzera la categoria sui movimenti transfer (sopravvivono).
- **Model legacy eliminati in questa PR** (operation.rb, transfer.rb, operations_helper.rb dead code, fixture operations.yml, test dei model legacy): le tabelle legacy restano nel DB ma sono isole di dati inerti. Migration E (`DropLegacyTablesForeignKeys`) toglie le FK dalle tabelle dismesse (operations, transfers, operation_withdrawals, withdrawals) perche' bloccavano i destroy di conti/categorie; le tabelle verranno droppate nella release successiva insieme alla FK di recurrence_rules verso movements.
- **Cambiamenti intenzionali di comportamento** (da segnalare nella PR): nota opzionale ovunque (prima obbligatoria sui trasferimenti); il conto non e' piu' obbligatorio in creazione operation e puo' essere rimosso in update (orfano); anche la API v1 e i tool MCP creano ora movimenti orfani senza conto (prima 422); i messaggi di errore di validazione cambiano chiave/messaggio; l'indice transfers include le righe senza categoria (aggiustamenti) e espone type_id.
- **Finding**: `Movement.with_sign` filtra per direzione facciata (utile nei tool MCP); le somme raggruppate usano `signed_sums_grouped` (tabella derivata, vedi finding sopra).

## Fix dalla review avversativa (2026-12-23)
Quattro subagent (idiomatics, duplication, linter, coverage) sul diff completo. Fix applicati:
- **Mapper condiviso `Movement.sides_for(sign, account_id)`**: il mapping segno+conto → lati viveva in 3 copie (controller, OperationInput, tool MCP update); ora un solo punto.
- **Forecast con nessuna regola attiva**: la clausola raw `NOT IN (?)` con array vuoto sanitizza a `NOT IN (NULL)` (mai vero in MySQL) ed escludeva le occorrenze realized dalla media storica; ora saltata quando master_ids e' vuoto. Bug presente anche nel legacy, ereditato nel port.
- **Broadcast solo operation-kind**: i movimenti transfer (anche categorizzati o figli di master ricorrenti) non vanno piu' sul canale "operations" con shape sbagliata; le liste transfer si invalidano col cache stamp. Il reader `sign` ritorna nil per le righe a due lati.
- **Destroy conto**: reload via scope precaricato (no N+1), payload con `Movement.facade_json`, broadcast solo delle righe operation-kind risultanti.
- **Update categoria**: `update_all` invece di update per riga; broadcast solo operation-kind.
- **Validazioni**: `accounts_open_at_movement_date` anche in update quando cambiano data o lati (le righe storiche grandfathered restano updatabili); `at_least_one_side_or_category` accetta il sign memorizzato, cosi' gli aggiustamenti senza categoria restano validi dopo il destroy del conto (prima restavano righe invalide bloccate, come nel legacy).
- **Facade operations**: sign nullo esplicito in PATCH non converte piu' in addebito (fallback al segno attuale); create/bulk con conto ma senza segno → 422 (il legacy falliva la validazione di presence).
- **Migration B auto-contenuta**: SQL inline nella migration invece della chiamata al service `LegacyMovementCopy` (le migration sono storia immutabile; il service e' stato eliminato e il test ora esegue la migration direttamente).
- **Test aggiunti**: destroy conto con aggiustamento senza categoria, side-effect DB del destroy categoria, contratto API v1 senza conto (201 orfano), filtro sign MCP, update MCP happy path, rami di movement_params, transfer con categoria via HTTP, realize/materialize di master orfano, contenuto della regola ricorrente, FK di movements, equivalenza SQL-vs-Ruby di signed_amount, scenari forecast con valori attesi esatti.
- **Follow-up tracciato per la release di drop**: riaggiungere la FK di recurrence_rules verso movements contestualmente al drop delle tabelle legacy (finche manca, recurrence_rules non ha vincolo DB).
