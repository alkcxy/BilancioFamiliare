# API per registrare spese da una AI (token personale)

Endpoint pensato per essere chiamato da qualsiasi assistente AI (Mistral, Claude,
 ecc.) con una semplice richiesta HTTP e un token personale. Non serve MCP.

## 1. Ottieni un token

Loggati nell'app (JWT di sessione) e crea un token personale:

```bash
curl -X POST https://bilancio.example.com/api_tokens.json \
  -H "Authorization: Bearer <JWT_DI_SESSIONE>" \
  -H "Content-Type: application/json" \
  -d '{"name": "Mistral", "scopes": ["operations:create", "types:read", "operations:read"]}'
# → 201 {"id": 1, "name": "Mistral", "scopes": [...], "token": "<API_TOKEN>", ...}
```

Il token in chiaro viene mostrato **una sola volta**. Scope disponibili:

| scope | permette |
|---|---|
| `operations:create` | `POST /api/v1/operations` (scrittura, va richiesta esplicitamente) |
| `operations:update` | `PATCH /operations/:id.json`, `POST /operations/:id/realize`, `suppress`, `unsuppress` |
| `operations:read` | `GET /operations.json`, calendario mese/anno, `period_summary`, `forecast`, `chart_data`, `spending_limit_status` |
| `types:create` / `types:update` | `POST /types.json`, `PATCH /types/:id.json` |
| `types:read` | `GET /types.json` (param opzionale `q`: filtra per nome o descrizione) |
| `accounts:create` / `accounts:update` | `POST /accounts.json`, `PATCH /accounts/:id.json` |
| `accounts:read` | `GET /accounts.json`, `GET /accounts/:id.json`, `GET /accounts/summary.json`, `GET /accounts/flows.json`, `GET /accounts/:id/movements.json`, `GET /accounts/:id/balance.json` |
| `transfers:create` / `transfers:update` | `POST /transfers.json`, `PATCH /transfers/:id.json`, `POST /transfers/:id/realize`, `suppress`, `unsuppress` |
| `transfers:read` | `GET /transfers.json` (param opzionale `q`: filtra per nota, nome dei conti di uscita/entrata, nome categoria), `GET /transfers/:id.json`, `GET /transfers/calendar/:year/:month.json`, `GET /transfers/calendar/year/:year.json` |
| `recurrences:read` | `GET /recurrences.json` (elenco regole di ricorrenza con occorrenze pianificate) |
| `recurrences:update` | `PATCH /recurrences/:id.json` (modifica i parametri di una ricorrenza), `POST /recurrences/:id/deactivate.json` (interrompe una ricorrenza) |
| `users:read` | `GET /users.json` |

Gli scope `recurrences:*` coprono le regole di **entrambi** i kind (operazioni e trasferimenti): sono scope trasversali dedicate alla pagina Ricorrenze, distinti da `operations:*` e `transfers:*` che restano validi solo per i rispettivi endpoint di facade.

La `PATCH /recurrences/:id.json` sostituisce i parametri della regola e la
riattiva, mantenendo le date soppresse. Non è un aggiornamento parziale: i
parametri non applicabili alla nuova forma vengono azzerati, e `last_date` e
`amount` assenti o vuoti rimuovono rispettivamente la data di fine e
l'override dell'importo.

| campo | note |
|---|---|
| `repeat` | `0` interrompe la ricorrenza, come la `deactivate`; con `1` aggiorna i parametri qui sotto |
| `interval` | intero da 1 in su, obbligatorio salvo `repeat=0` |
| `type` | `1` giorni, `2` settimane, `3` mesi; obbligatorio salvo `repeat=0` |
| `wday` | giorno della settimana, `0` domenica fino a `6` sabato; obbligatorio con `type=2`, e con `type=3` se manca `day_of_month` |
| `day_of_month` | da 1 a 31, solo con `type=3`, in alternativa a `week` e `wday` |
| `week` | da 1 a 5 (5 vuol dire l'ultima), solo con `type=3` senza `day_of_month`, insieme a `wday` |
| `last_date` | data di fine `YYYY-MM-DD`, opzionale |
| `amount` | importo positivo, per esempio `"12.50"`, applicato alle occorrenze future senza toccare il movimento master; opzionale |

```bash
curl -X PATCH https://bilancio.example.com/recurrences/1.json \
  -H "Authorization: Bearer <API_TOKEN>" \
  -H "Content-Type: application/json" \
  -d '{"repeat": 1, "interval": 1, "type": 3, "day_of_month": 10, "amount": "12.50"}'
```

Risponde `200` con il JSON della regola, che include `amount_override` ed
`effective_amount`. Un id sconosciuto risponde `404`, parametri non validi
rispondono `422` con `{"error": "..."}` e la regola resta com'era.

Un token senza lo scope richiesto risponde **403**. Il JWT di sessione ha sempre accesso completo. **Default: solo lettura** (`types:read`, `users:read`, `operations:read`); la scrittura va aggiunta esplicitamente. **Niente scope di cancellazione**: non esiste alcuno scope `*:destroy` — `DELETE` su accounts, transfers, operations (e ogni altra risorsa) risponde sempre **403** per gli API token; la distruzione resta possibile solo con il JWT di sessione.

**Scadenza**: alla creazione si può passare `expires_at` (data `YYYY-MM-DD`, valido fino a fine di quel giorno); senza, il token non scade mai. Un token scaduto risponde **401** come uno revocato. Esempio: `{"name": "AI", "scopes": ["operations:create"], "expires_at": "2027-01-31"}`.

Gli API token sono **default-deny**: solo le azioni elencate nella tabella sopra sono permesse; tutto il resto (destroy, bulk, gestione token) risponde 403. La creazione e revoca dei token (`/api_tokens.json`) è réservée al JWT di sessione: un API token non può creare altri token. Elenco e revoca:

```bash
curl https://bilancio.example.com/api_tokens.json -H "Authorization: Bearer <JWT>"
curl -X DELETE https://bilancio.example.com/api_tokens/1.json -H "Authorization: Bearer <JWT>"
```

## 2. Registra la spesa

```bash
curl -X POST https://bilancio.example.com/api/v1/operations \
  -H "Authorization: Bearer <API_TOKEN>" \
  -H "Content-Type: application/json" \
  -d '{"amount": "12,50", "note": "Caffè al bar", "type": "Alimentari"}'
```

Payload (tutti i campi tranne `amount` e `type` sono opzionali):

| campo | tipo | default | note |
|---|---|---|---|
| `amount` | numero o stringa | — | accetta `12.5`, `"12,50"`, `"€ 12,50"` |
| `type` | id o nome categoria | — | case-insensitive; se manca, 422 con l'elenco dei nomi validi |
| `note` | stringa | — | descrizione libera |
| `date` | `YYYY-MM-DD` | oggi | — |
| `sign` | `"-"` o `"+"` | `"-"` (spesa) | `"+"` per un'entrata |
| `user` | id, nome o email | utente del token | membro della famiglia |

Risposte:

- `201` → JSON dell'operazione creata (`id`, `date`, `sign`, `amount`, `type`, `user`, ...)
- `401` → `{"error": "Not Authorized"}` — token mancante, sconosciuto, revocato o utente bloccato
- `403` → `{"error": "Not allowed for API tokens"}` (azione non prevista per i token) oppure `{"error": "Token missing required scope '<scope>'"}`
- `422` → `{"campo": ["messaggio"]}` con il motivo (es. tipo sconosciuta, importo non valido)
- `429` → `{"error": "Too many requests: max 60 per minute per user"}` — limite **per processo** (in deployment multi-worker il limite effettivo è 60 × worker)

## 3. Esempio prompt per l'AI

> Quando l'utente ti dice una spesa, chiama `POST /api/v1/operations` con
> `Authorization: Bearer <API_TOKEN>`, `amount` come numero, `type` scegliendo
> il nome più vicino tra quelli restituiti da `GET /types.json`, `note` con la
> descrizione. Se la risposta è 422, leggi il messaggio e riprova correggendo.

## 4. Server MCP in-app

Lo stesso token funziona anche con il server MCP montato su `/mcp`
(streamable-http): tool `bilancio_add_operation`, `bilancio_list_types`,
`bilancio_list_accounts`, con gli scope richiesti per tool. Configurazione
client e note di sicurezza in [docs/mcp-server.md](mcp-server.md).
