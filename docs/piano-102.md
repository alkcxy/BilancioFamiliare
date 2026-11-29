# Piano issue #102 — sticky navbar su mobile: l'issue ha ancora senso?

## Esito: SÌ, il problema è ancora presente nel codice attuale

Verifiche su master (branch feature/102, sincronizzato con origin):

- `app/frontend/App.vue:61` — il `<nav class="navbar ...">` è dentro
  `.container` e **non ha `sticky-top`**: il tentativo dell'issue è stato
  revertito, quindi ora la navbar non è sticky da nessuna parte (né mobile
  né desktop).
- `app/frontend/router/index.ts:36` — il router usa ancora
  `createWebHashHistory()`, come ipotizzato nell'issue.
- `app/frontend/stylesheets/application.css` — contiene solo 2 regole
  (font-size tabella, colore negativo): nessun `overflow` su `html`/`body`,
  quindi nessun CSS globale "trappola" il contesto sticky.
- `git log app/frontend/App.vue` — ultimo commit `baf280e` (PR #118);
  nessun fix sticky dopo il commit FAB `7275776` (PR #101).
- `ImportView.vue` contiene ancora i `table-responsive` (righe 749, 833,
  917) — l'indizio dell'issue resta valido.
- Nota: `MonthSpendingTop.vue` imposta `document.body.style.overflow =
  'hidden'` quando la modale è aperta — da tenere presente, ma è temporaneo.

## Piano di implementazione

1. Aggiungere `sticky-top` al `<nav>` in `App.vue` (riprovare l'approccio 1
   dell'issue) oppure `<Teleport to="body">` per il nav come fallback garantito.
2. Verificare che Bootstrap 5 `.sticky-top` (position: sticky; top: 0;
   z-index: 1020) non venga sovrascritto da `.navbar` (position: relative in
   BS5? no: `.navbar` non imposta position, quindi sticky prevale).
3. Controllare interazione con il FAB (z-index 1040) e con il menu
   hamburger collassato.

## Ambiente

Docker stack (`bilanciofamiliare-web-1` in running). Test automatici:
`docker-compose exec web yarn test`. Verifica visiva reale su mobile non
possibile in questo ambiente: test plan manuale con DevTools responsive +
dispositivo reale.

## Strategia di test

- `yarn test` (Vitest) dopo la modifica.
- Test manuale strutturato: desktop e mobile (Safari iOS / Chrome Android),
  scroll su `/operations`, `/operations/import`, `/types`; verificare che la
  navbar resti fissa e che l'hamburger funzioni.
