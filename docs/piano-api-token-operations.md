# Piano — issue #89: inserire spese via AI con un token (senza MCP)

Branch: `feature/api-token-operations` da master (`921d028`).

## Cosa dice l'issue e cosa cambia

L'issue #89 chiede un MCP server TypeScript per Claude Code. La richiesta dell'utente
è più ampia: deve funzionare con qualsiasi AI (Mistral ecc.), in modo robusto, con un
token. Un MCP server vive solo dentro client MCP: un semplice endpoint HTTP con un
API token personale è equivalente per l'AI e molto più portabile. Quindi: niente
pacchetto `mcp/`, invece API REST pubblica + token dedicated.

## Design

1. **Tabella `api_tokens`**: `user_id` (FK cascade), `name`, `token_digest` (SHA256,
   indice unique), `last_used_at`, `revoked_at`, timestamps. Il token in chiaro
   (`SecureRandom.urlsafe_base64(32)`) viene mostrato una sola volta alla creazione.
2. **Gestione token** (auth JWT di sessione, come il resto dell'app):
   `POST /api_tokens.json {name}` → 201 con `token` in chiaro; `GET /api_tokens.json`
   → lista senza digest; `DELETE /api_tokens/:id.json` → revoca (soft). Cross-user: 404.
3. **Auth**: `ApplicationController#authorize` prova prima il JWT (come oggi), poi
   `Authorization: Bearer <api_token>` via digest: non revocato, user non `blocked`.
   Aggiorna `last_used_at` al massimo una volta al minuto.
4. **Endpoint per le AI**: `POST /api/v1/operations` (accetta JWT o api token):
   - `amount`: numero o stringa ("12,50", "12.50", "€ 12,50")
   - `note`: opzionale
   - `date`: opzionale, default oggi
   - `sign`: default `-` (spesa)
   - `type`: id oppure nome (case-insensitive); se manca → 422 con l'elenco dei nomi validi
   - `user`: id, name o email; default = utente del token
   - `withdrawal_ids`: opzionale, passa alla validazione esistente
   Risposte: 201 + JSON operazione; 422 con `errors` leggibile (già supportato dal
   wrapper frontend); 401 token mancante/invalido/revocato; 429 al superamento del rate limit.
5. **Rate limit**: 60 richieste/minuto per utente via `Rails.cache` (niente nuove gemme).
6. **Docs**: `docs/api-operations.md` con esempi curl e formato errori, pensato per essere
   incollato in un prompt di una AI qualsiasi.

## Ambiente

Stack Docker up. Test: `docker compose exec web bin/rails test`. Niente cambio frontend.

## Strategia di test (TDD)

- Model `ApiToken`: generazione/digest unico, `authenticate_by_token`, revoca, scope attivi.
- `authorize`: JWT ok, api token ok, revocato → 401, user blocked → 401, ignoto → 401.
- `ApiTokensController`: create mostra il token una volta, list non lo mostra, destroy
  revoca, cross-user → 404.
- `Api::V1::OperationsController`: happy path minimo, amount come stringa, default
  date/sign/user, type per nome e per id, user per name, 422 type mancante (con elenco),
  422 type disabilitato, 422 amount invalido, 401, 429 throttle.
