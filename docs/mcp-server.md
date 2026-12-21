# Server MCP in-app (issue #217)

BilancioFamiliare espone un server MCP `streamable-http` montato dentro
l'app Rails sul path `/mcp`, dietro lo stesso reverse proxy HTTPS
dell'applicazione. Permette a Vibe (CLI, Desktop e app mobile) di registrare
spese e consultare dati usando lo **stesso token API personale** dell'app.

## Tool disponibili

| tool | scope richiesto | cosa fa |
|---|---|---|
| `bilancio_add_operation` | `operations:create` | registra una spesa/entrata (stessa validazione di `POST /api/v1/operations`) |
| `bilancio_list_operations` | `operations:read` | elenca le operazioni con filtri anno/mese/conto/categoria/segno/limite |
| `bilancio_update_operation` | `operations:update` | modifica un'operazione esistente (id obbligatorio, solo i campi passati) |
| `bilancio_add_transfer` | `transfers:create` | registra un trasferimento tra conti o un aggiustamento (un solo lato) |
| `bilancio_list_transfers` | `transfers:read` | elenca i trasferimenti con filtri anno/mese/conto/limite |
| `bilancio_update_transfer` | `transfers:update` | modifica un trasferimento esistente (id obbligatorio) |
| `bilancio_list_accounts` | `accounts:read` | elenca i conti (id, nome, tipo, IBAN, saldo, apertura) in JSON |
| `bilancio_create_account` | `accounts:create` | crea un conto (nome obbligatorio, kind bank/cash/investment) |
| `bilancio_update_account` | `accounts:update` | modifica un conto esistente (id obbligatorio) |
| `bilancio_list_types` | `types:read` | elenca le categorie abilitate in JSON |
| `bilancio_create_type` | `types:create` | crea una categoria (nome obbligatorio, flag income/disabled) |
| `bilancio_update_type` | `types:update` | modifica una categoria esistente (per id o nome) |
| `bilancio_list_users` | `users:read` | elenca gli utenti (id, nome, email, blocked) |

Il perimetro copre tutto ciò che un token API può fare tranne il destroy,
che non è mai esposto né via HTTP né via MCP. La mappa tool → scope in
`BilancioMcpEndpoint::TOOL_SCOPES` è default-deny: un tool non mappato
risponde 403 per ogni token.

Dettagli:
- `bilancio_add_operation` accetta `amount` anche come stringa (`"12,50"`,
  `"€ 12.50"`), `type` come nome o id, `account` opzionale come nome o id,
  `sign` (`-` default, `+` entrata), `date` ISO (default oggi), `user`
  (default: utente del token), `note`.
- Gli errori di validazione arrivano come result MCP con `isError: true` e
  **gli stessi messaggi** dei 422 dell'API HTTP (convenzione JSON-RPC: la
  risposta HTTP resta 200).
- `tools/list` elenca tutti e tre i tool; il controllo dello scope avviene su
  `tools/call` (403 HTTP se il token non ha lo scope richiesto).

## Configurazione client Vibe

Crea un token dalla pagina **API Token** dell'app con gli scope necessari
(es. `operations:create`, `types:read`, `accounts:read`), poi:

```bash
vibe mcp add bilancio --url https://<dominio>/mcp --transport streamable-http \
  --header "Authorization=Bearer <API_TOKEN>"
```

Su mobile vale la stessa URL e lo stesso header.

## Produzione

- **HTTPS obbligatorio**: `/mcp` deve essere servito solo dal vhost HTTPS
  dell'app (stesso reverse proxy); non esporre il path in chiaro.
- **`MCP_ALLOWED_HOSTS`**: il transport MCP valida l'header `Host`. Di default
  accetta solo loopback (dev). In produzione imposta la variabile d'ambiente
  con il dominio pubblico, es. `MCP_ALLOWED_HOSTS=bilancio.example.com`
  (lista separata da virgole per più host).
- **Rate limit**: le call di `bilancio_add_operation` condividono il contatore
  60/min per utente con `POST /api/v1/operations` (risposta 429 oltre il limite).
- **Sessioni**: il transport è in mode stateful con sessioni in memoria; puma
  gira single-process in questo deployment. Se puma venisse scalato a più
  worker, servono sessioni condivise oppure il mode `stateless: true`
  (richiede client con lifecycle moderno 2026-07-28).
- La gem `mcp` entra nell'immagine Docker dal Gemfile al prossimo build:
  **image change = deploy** (bump `BILANCIO_VERSION`, pull, up).

## Sicurezza

- **Revoca**: revoca il token dalla pagina API Token: le richieste MCP smettono
  subito di funzionare (401), come per l'API HTTP.
- **Nessun destroy via MCP**: i tool esposti sono solo lettura e creazione
  operazione; non esiste alcun tool di cancellazione.
- **Scope per tool**: il token può fare solo ciò che i suoi scope consentono
  (403 su `tools/call` con scope mancante).
- **Log**: l'endpoint è una Rack app montata (non un controller): Rails non
  logga i parametri e il codice non logga header né body. Nessun token o
  payload sensibile finisce nei log.
- **Importi**: passano dalla stessa validazione dell'API (massimo 9.999.999.999,99).
