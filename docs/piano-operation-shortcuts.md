# Piano — issue #18: shortcuts for frequent operations (stato finale del branch)

## Issue
#18 — "Create shortcuts for frequent operations" (label: enhancement). Il body dell'issue è vuoto.

## Scope finale (dopo i rework di review)
Le scorciatoie vivent SOLO sul FAB "+" di nuova operazione (App.vue → FrequentOperationsFab):
una colonna verticale ondulata di max 5 pill sopra il FAB, mostrata al primo hover/tap.
La card "Operazioni frequenti" in HomeView è stata rimossa.

## Come funziona
1. `app/frontend/utils/frequentOperations.ts` — `frequentOperations(ops, limit = 5, today = localToday())`:
   - chiave di gruppo `sign|type_id|user_id` (amount/nota non separano i gruppi);
   - `count` = occorrenze, `lastDate` = data max, `amount`/`note` = occorrenza più recente (a parità di data, l'ultima incontrata);
   - filtro futuro: un gruppo è escluso solo se TUTTE le sue occorrenze hanno `date > today`;
     `today` di default è la data LOCALE (getFullYear/getMonth/getDate), non UTC;
   - ordinamento: count desc, lastDate desc, key asc.
   - `frequentOperationQuery(f)` → `{ path: '/operations/new', query: { type_id, sign, user_id, amount, note } }`.
2. `app/frontend/components/FrequentOperationsFab.vue` — wrapper fixed 20×22rem bottom-right con
   `pointer-events:none` (la pagina sotto resta interattiva); `pointer-events:auto` solo su FAB e pill.
   - apertura: `@mouseenter` solo sul FAB (+ `@focusin` da tastiera, primo tap touch via `@click.capture` con preventDefault);
   - chiusura: `@mouseleave/@focusout` su FAB e fan-layer con controllo `relatedTarget` (dentro il gruppo non chiude),
     timer 180ms; `@keydown.esc` chiude; click/touchstart fuori dal componente chiude (listener su document);
   - layout: colonna verticale ondulata sopra il centro del FAB — satellite i: `top = cy - (i+1)*3.25rem`,
     `left = cx ± 1.5rem` alternato, `translate(-100%,-50%)`; pill `rounded-pill` con nome completo + segno + importo,
     max-width 12rem + ellipsis, colori per segno, nessun badge count;
   - `<Transition name="fan">` con enter/leave speculari (opacity + scale 0.18s, origin bottom-right);
   - lazy load: `operationService.year(anno corrente)` solo al primo show, con retry dopo errore
     (`loaded` reset nel catch); stati loading/errore/vuoto nel layer;
   - a11y: `role="menu"` + `aria-label` sul fan-layer, `aria-expanded` sul FAB legato a `open`.
3. `app/frontend/views/operations/OperationForm.vue` — in create legge i query param delle scorciatoie:
   `type_id`, `sign` (solo '+'/'-'), `user_id` (solo intero presente nella lista utenti, altrimenti utente corrente),
   `amount` (numero finito > 0), `note`.
4. `app/frontend/views/operations/OperationShow.vue` — il "+" duplica anche amount e note.

## Test (Vitest, locali)
- `app/frontend/__tests__/frequentOperations.test.ts` — grouping per segno/tipo/utente, count/lastDate/amount dell'ultima
  occorrenza, ordinamento, limite, filtro futuro (solo gruppi con tutte occorrenze future esclusi), default `today` locale.
- `app/frontend/__tests__/FrequentOperationsFab.test.ts` — apertura solo da FAB, relatedTarget, timer 180ms, retry,
  pointer-events, geometria ondulata, pill con nome completo, Transition, a11y (esc/aria/menu), tap touch (preventDefault
  vs navigazione), click fuori chiude, stati vuoto/errore, lazy load una sola volta.
- `app/frontend/__tests__/OperationForm.test.ts` — pre-fill e validazione dei query param (sign valido, user_id valido/ignoto, amount).

## Ambiente
- Test frontend in locale con Vitest (`npm ci` nel worktree, node v26). Backend non toccato → nessun test Rails.
