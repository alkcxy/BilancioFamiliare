# Piano — issue #217: server MCP in-app per registrare spese da Vibe (mobile)

## Issue
#217 — Server MCP `streamable-http` dentro il deployment Rails: tool `bilancio_add_operation`, `bilancio_list_types`, `bilancio_list_accounts`; auth con lo stesso `ApiToken` (Bearer, scope per tool); rate limit ereditato 60/min; test Rails per auth/scope/happy path; doc con config client e note di sicurezza.

## Ambiente
- Worktree `.worktrees/issue-217-mcp-server` da master (50aa3f4), montato su `/bilancio` (override-217.yml).
- **Gem nuova**: `mcp ~> 1.14` (SDK ufficiale Model Context Protocol, Apache-2.0) aggiunta al Gemfile; bundle install eseguita dall'entrypoint all'avvio del container (Gemfile.lock aggiornato, da committare). Verifica API letta dai sorgenti della gem installata in `/usr/local/bundle/gems/mcp-1.14.0`.

## Scelte di design
1. **SDK ufficiale `mcp`** invece di implementare il protocollo a mano: `MCP::Server` + `MCP::Server::Transports::StreamableHTTPTransport` (Rack app con `call(env)`), montata in Rails su `/mcp`.
2. **Deviazione dalla issue**: niente script separato `bin/mcp_bridge` — l'endpoint è montato **dentro** l'app Rails (stesso container web/as, stesso reverse proxy HTTPS, path `/mcp`). Meno processi da supervisionare in produzione, stessa auth e stesso DB.
3. **Transport**: mode **stateful** (default SDK, sessioni in memoria — puma gira single-process in dev e in prod, nessun `workers` configurato: le sessioni in memoria sono sicure; il mode stateless richiederebbe il lifecycle moderno 2026-07-28 e client più recenti) ed `enable_json_response: true` (risposte JSON invece di SSE per i POST: niente problemi di buffering del proxy, più semplice da testare). `allowed_origins: :any` (client non-browser con bearer token su ogni richiesta, come indicato nei commenti dell'SDK); `allowed_hosts` da env `MCP_ALLOWED_HOSTS` (default: solo loopback, quindi dev funziona; in produzione va impostato al dominio pubblico — documentato). Caveat documentato: se puma venisse scalato a più worker, servono sessioni condivise o il mode stateless.
4. **Auth custom in front del transport** (`app/mcp/bilancio_mcp_endpoint.rb`, Rack app montata con un lambda che risolve l'endpoint corrente): lookup `ApiToken.authenticate_by_token` (stesso digest dell'app), check utente bloccato, `touch_last_used!`; 401 JSON senza token valido. Su `tools/call` parse del body JSON-RPC per il nome del tool e check dello scope richiesto (`operations:create` / `types:read` / `accounts:read`) → 403 JSON. Imposta `env["mcp.auth_info"]` (AccessToken con subject = user id, scopes, claims) che l'SDK espone ai tool come `server_context.auth_info`.
5. **Rate limit ereditato**: il contatore condiviso `Api::V1::OperationsController.throttled?(user_id)` applicato alle call di `bilancio_add_operation` → 429 (stesso budget 60/min dell'API HTTP).
6. **Riuso della logica di validazione**: nuova classe `OperationInput` (app/services) che incapsula parse_amount/parse_date/resolve_type/resolve_user/resolve_account con **gli stessi identici messaggi di errore** dell'endpoint API; `Api::V1::OperationsController` viene refactored per usarla (i test esistenti devono restare verdi) e il tool MCP la riutilizza. Nessun duplicato.
7. **Errori di validazione nel tool**: convenzione JSON-RPC — HTTP 200 con result `isError: true` e testo contenente gli stessi messaggi del 422 API (documentato; un 422 HTTP romperebbe i client MCP).
8. **Scope**: nessun scope ApiToken nuovo; `tools/list` elenca tutti e tre i tool, il gate scope è su `tools/call`.
9. **Logging**: endpoint Rack montato (non controller) → Rails non logga i param; nel codice non si loggano header né body (nessun token/payload sensibile nei log).

## Strategia di test
- Nuovo `test/controllers/mcp_endpoint_test.rb`: 401 senza token / token sconosciuto / revocato / utente bloccato; handshake `initialize` + `tools/list` con i tre tool; happy path dei tre tool (add_operation crea l'operazione, list_types/list_accounts restituiscono JSON); 403 per scope mancante su ciascun tool; 429 con rate limit stubbato (pattern esistente); errore di validazione come result isError con lo stesso messaggio dell'API.
- `test/controllers/api/v1/operations_controller_test.rb` deve restare verde dopo il refactor su OperationInput.
- Prova manuale con curl del handshake MCP completo sul server attivo.
- Suite complete verdi + rubocop/eslint + vue-tsc prima della PR.

## Docs
- Nuovo `docs/mcp-server.md`: config client Vibe (CLI e mobile) con `vibe mcp add bilancio --url https://<dominio>/mcp --transport streamable-http --header "Authorization=Bearer <API_TOKEN>"`, variabile `MCP_ALLOWED_HOSTS` in produzione, note di sicurezza (revoca token dalla pagina API Token, niente destroy via MCP, solo HTTPS, rate limit condiviso con l'API).
- Rimando in `docs/api-operations.md`.

## Prerequisiti
- Gem `mcp` (già installata nel container di dev; in produzione entra nell'immagine Docker dalla Gemfile al prossimo build — image change = deploy, da signaler nel body PR).
- Nessun altro prerequisito esterno: nessuna migrazione, nessuno scope nuovo.

## Revisione review (PR #228)
- Review avversativa con 4 subagent (idiomaticita', duplicazioni, linter, copertura test).
- Fix applicati nel commit 2c268a8: scope gate default-deny (tool non mappato = 403), nil invece di TypeError su params malformati, Type.enabled, commenti in inglese, reset contatore rate limit tra test.
- Nuovi test: token scaduto 401, tool sconosciuto 403, params malformati e batch mai 500, rami di validazione del tool, uguaglianza messaggi MCP/HTTP, rami sign/account via HTTP.
- Verificato sui sorgenti della gem mcp 1.14: batch rifiutati con -32600, validate_object_params! prima del dispatch, server_context passato solo ai tool che lo dichiarano, input_schema validato prima del tool (i rami "mancante"/"deve essere" sono irraggiungibili via MCP).
- Differiti a follow-up: service di auth ApiToken condiviso, sorgente unica tool->scope, parser data condiviso, rate limiter in service.
