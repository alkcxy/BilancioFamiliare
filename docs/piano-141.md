# Piano issue #141 — volume Docker per i gems

## Esito: issue già risolta su master, nessun codice da scrivere

L'issue chiede di aggiungere un named volume per il bundle path in
`docker-compose.yml`. La modifica è già presente su master (introdotta dal
commit 5acd6f2, PR #138):

- `docker-compose.yml` monta `bundle_gems:/usr/local/bundle` nel service `web`
  e dichiara il volume `bundle_gems:` nella sezione `volumes:`.

## Verifiche eseguite (ambiente: Docker, stack `bilanciofamiliare` in running)

- `docker volume ls` mostra `bilanciofamiliare_bundle_gems` esistente.
- `docker inspect bilanciofamiliare-web-1` conferma il mount
  `bilanciofamiliare_bundle_gems -> /usr/local/bundle`.
- Il volume contiene 134 gems in `/usr/local/bundle/gems`.
- `bundle install` nel container esegue in 0 secondi ("Bundle complete!"),
  cioè è una no-op quando `Gemfile.lock` non cambia — lo scopo dell'issue.

## Note

- Il `Dockerfile` non esegue `bundle install` nel layer (l'entrypoint lo fa
  all'avvio, per aggirare i timeout di build dietro proxy TLS). Quindi il
  volume viene popolato al primo avvio e persiste nei `--force-recreate`:
  comportamento corretto. Se il volume venisse cancellato, l'entrypoint
  ripopola tutto al riavvio.
- Azione suggerita: chiudere l'issue #141 come già implementata da PR #138.
