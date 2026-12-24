<script setup lang="ts">
import { ref, computed, onMounted, onUnmounted, watch } from 'vue'
import { parseCsv, inferSign } from '../../lib/csvParser'
import { operationService } from '../../services/operationService'
import { transferService, type TransferPayload } from '../../services/transferService'
import { typeService } from '../../services/typeService'
import { userService } from '../../services/userService'
import { accountService } from '../../services/accountService'
import { api } from '../../lib/api'
import { useAuthStore } from '../../stores/auth'
import type { Account, Type, User } from '../../types'
import { currency } from '../../utils/format'

const auth = useAuthStore()

const types = ref<Type[]>([])
const users = ref<User[]>([])
const accounts = ref<Account[]>([])

onMounted(async () => {
  ;[types.value, users.value, accounts.value] = await Promise.all([typeService.getList(), userService.getList(), accountService.getList()])
  globalUserId.value = auth.currentUser?.id ?? null
})

// ── CSV column mapper state ─────────────────────────────────────────────────
const headers = ref<string[]>([])
const csvRows = ref<string[][]>([])
const dateCol = ref(0)
const noteCol = ref(1)
const amountCol = ref(2)
const accountCol = ref<number | null>(null)
const fromCol = ref<number | null>(null)
const toCol = ref<number | null>(null)
const showColMapper = ref(false)

// ── Editable row state ──────────────────────────────────────────────────────
type DuplicateMatch = {
  id: number; amount: number; date: string; note: string; kind: 'probable' | 'possible' | 'contextual'
  sign?: string; type_name?: string | null; user_name?: string | null
}
type SavedOperation = { id: number; date: string; note: string; amount: number; sign: string; kind: RowKind; type: { name: string } | null; user: { name: string } | null; action: 'created' | 'updated' }
type RowKind = 'operation' | 'transfer' | 'adjustment'
type Row = {
  date: string
  note: string
  rawNote: string
  kind: RowKind
  sign: '+' | '-'
  amount: string
  accountId: number | null
  fromAccountId: number | null
  toAccountId: number | null
  typeId: number | null
  userId: number | null
  selected: boolean
  duplicates: DuplicateMatch[] | null
  selectedDuplicate: DuplicateMatch | null
  updateExisting: boolean
  checkingDuplicates: boolean
}

const rows = ref<Row[]>([])
const skippedRows = ref<Row[]>([])
const skippedOpen = ref(false)
const savedResult = ref<{ operations: SavedOperation[] } | null>(null)

// ── Duplicate comparison modal ──────────────────────────────────────────────
type ModalEntry = { row: Row; contextualMatches: DuplicateMatch[] | null; loadingContextual: boolean }
const modalEntry = ref<ModalEntry | null>(null)

async function openDuplicateModal(row: Row): Promise<void> {
  modalEntry.value = { row, contextualMatches: null, loadingContextual: true }
  const currentEntry = modalEntry.value
  try {
    const payload: Record<string, unknown> = {
      date: row.date,
      amount: parseFloat(row.amount),
      note: row.note,
      type_id: row.typeId,
    }
    const excludeIds = (row.duplicates ?? []).map(d => d.id)
    const result: DuplicateMatch[] = await api.post('/operations/check_contextual.json', { row: payload, exclude_ids: excludeIds })
    if (modalEntry.value === currentEntry) currentEntry.contextualMatches = result ?? []
  } catch {
    if (modalEntry.value === currentEntry) currentEntry.contextualMatches = []
  } finally {
    if (modalEntry.value === currentEntry) currentEntry.loadingContextual = false
  }
}
function closeDuplicateModal() { modalEntry.value = null }

// Global fill-all defaults
const globalTypeId = ref<number | null>(null)
const globalUserId = ref<number | null>(null)
const sourceAccountId = ref<number | null>(null)

function applyGlobalType() {
  if (globalTypeId.value) rows.value.forEach(r => { if (!r.typeId) r.typeId = globalTypeId.value })
  scheduleBatchDuplicatesCheck()
}
function applyGlobalUser() {
  if (globalUserId.value) {
    rows.value.forEach(r => { r.userId = globalUserId.value })
    skippedRows.value.forEach(r => { r.userId = globalUserId.value })
  }
}

function matchTypeId(name?: string | null): number | null {
  if (!name) return null
  const lower = name.toLowerCase()
  return types.value.find(t => t.name.toLowerCase() === lower)?.id ?? null
}

// match a CSV cell against the own accounts, by IBAN or by name
function matchAccount(cell: string | undefined): Account | null {
  const raw = (cell ?? '').trim()
  if (!raw) return null
  const lower = raw.toLowerCase()
  const iban = lower.replace(/\s/g, '')
  return accounts.value.find(a =>
    (a.iban && a.iban.replace(/\s/g, '').toLowerCase() === iban) ||
    a.name.toLowerCase() === lower,
  ) ?? null
}

const accountName = (id: number | null) => accounts.value.find(a => a.id === id)?.name ?? ''

// Pre-fill the row kind from the mapped columns and the note. The bank does
// not know that a bonifico goes to another own account, so every row stays
// editable: this only sets the initial values.
// Explicit from/to columns win; then a "da X"/"a X" note naming an own
// account becomes a transfer between that account and the row account.
function applyDetection(row: Row, cells?: string[]) {
  if (cells && fromCol.value !== null && toCol.value !== null) {
    const from = matchAccount(cells[fromCol.value])
    const to = matchAccount(cells[toCol.value])
    if (from && to && from.id !== to.id) {
      row.kind = 'transfer'
      row.fromAccountId = from.id
      row.toAccountId = to.id
      return
    }
  }
  const m = row.note.trim().match(/^(da|a)\s+(.+)$/i)
  if (!m) return
  const other = matchAccount(m[2])
  if (other && row.accountId && other.id !== row.accountId) {
    row.kind = 'transfer'
    if (m[1].toLowerCase() === 'da') {
      row.fromAccountId = other.id
      row.toAccountId = row.accountId
    } else {
      row.fromAccountId = row.accountId
      row.toAccountId = other.id
    }
    row.selected = true
    return
  }
  // a "da"/"a" note that does not name an own account stays skipped, as before
  row.selected = false
}

// ── File handling ───────────────────────────────────────────────────────────
const extracting = ref(false)
const errors = ref<string[]>([])
const submitting = ref(false)

const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/gif', 'image/webp']

async function onFile(e: Event) {
  const file = (e.target as HTMLInputElement).files?.[0]
  if (!file) return
  errors.value = []
  rows.value = []
  skippedRows.value = []
  skippedOpen.value = false
  showColMapper.value = false
  accountCol.value = null
  fromCol.value = null
  toCol.value = null

  if (IMAGE_TYPES.includes(file.type) || file.type === 'application/pdf') {
    await extractWithAI(file)
  } else {
    loadCsv(file)
  }
}

async function extractWithAI(file: File) {
  extracting.value = true
  try {
    const form = new FormData()
    form.append('file', file)
    if (sourceAccountId.value) form.append('account_id', String(sourceAccountId.value))
    const resp = await fetch('/operations/extract.json', {
      method: 'POST',
      headers: { Authorization: `Bearer ${auth.token}` },
      body: form,
    })
    if (!resp.ok) {
      const err = await resp.json()
      errors.value.push(err.error ?? 'Estrazione fallita.')
      return
    }
    const extracted: {
      date: string | null
      note: string
      amount: string | number | null
      from_account: string | null
      to_account: string | null
      kind?: 'operation' | 'transfer' | 'skip'
      type_name?: string | null
    }[] = await resp.json()

    skippedRows.value = extracted
      .filter(r => r.kind === 'skip')
      .map(r => ({
        date: r.date ?? '',
        note: r.note,
        rawNote: r.note,
        kind: 'operation' as RowKind,
        sign: '-',
        amount: r.amount == null ? '' : String(r.amount),
        accountId: sourceAccountId.value,
        fromAccountId: null,
        toAccountId: null,
        typeId: null,
        userId: globalUserId.value,
        selected: false,
        duplicates: null,
        selectedDuplicate: null,
        updateExisting: false,
        checkingDuplicates: false,
      }))

    // The AI returns the account sides directly: two different resolved own
    // accounts make a transfer, one resolved side makes an operation with the
    // derived sign, no side falls back to the source account.
    rows.value = extracted
      .filter(r => r.kind !== 'skip')
      .map(r => {
        const fromId = matchAccount(r.from_account ?? undefined)?.id ?? null
        const toId = matchAccount(r.to_account ?? undefined)?.id ?? null
        const isTransfer = fromId !== null && toId !== null && fromId !== toId
        const row: Row = {
          date: r.date ?? '',
          note: r.note,
          rawNote: r.note,
          kind: isTransfer ? 'transfer' : 'operation',
          sign: toId !== null && fromId === null ? '+' : '-',
          amount: r.amount == null ? '' : String(r.amount),
          accountId: fromId ?? toId ?? sourceAccountId.value,
          fromAccountId: isTransfer ? fromId : null,
          toAccountId: isTransfer ? toId : null,
          typeId: matchTypeId(r.type_name),
          userId: globalUserId.value,
          selected: true,
          duplicates: null,
          selectedDuplicate: null,
          updateExisting: false,
          checkingDuplicates: false,
        }
        return row
      })
    await checkDuplicates()
  } catch {
    errors.value.push("Errore di rete durante l'estrazione.")
  } finally {
    extracting.value = false
  }
}

function loadCsv(file: File) {
  const reader = new FileReader()
  reader.onload = (ev) => {
    const text = ev.target?.result as string
    const parsed = parseCsv(text)
    headers.value = parsed.headers
    csvRows.value = parsed.rows
    headers.value.forEach((h, i) => {
      const l = h.toLowerCase()
      if (/dat/.test(l)) dateCol.value = i
      else if (/not|desc/.test(l)) noteCol.value = i
      else if (/imp|amou|val/.test(l)) amountCol.value = i
      else if (/^(da|from|addebito|origine)/.test(l)) fromCol.value = i
      else if (/^(a\b|to\b|accredito|destinazione)/.test(l)) toCol.value = i
      else if (/cont|iban|account/.test(l)) accountCol.value = i
    })
    showColMapper.value = true
    buildRowsFromCsv()
  }
  reader.readAsText(file)
}

function buildRowsFromCsv() {
  rows.value = csvRows.value.map(r => {
    const raw = r[amountCol.value] ?? ''
    const { sign, amount } = inferSign(raw)
    const row: Row = {
      date: r[dateCol.value] ?? '',
      note: r[noteCol.value] ?? '',
      rawNote: r[noteCol.value] ?? '',
      kind: 'operation',
      sign,
      amount,
      accountId: (accountCol.value !== null ? matchAccount(r[accountCol.value]) : null)?.id ?? sourceAccountId.value,
      fromAccountId: null,
      toAccountId: null,
      typeId: globalTypeId.value,
      userId: globalUserId.value,
      selected: true,
      duplicates: null,
      selectedDuplicate: null,
      updateExisting: false,
      checkingDuplicates: false,
    }
    applyDetection(row, r)
    return row
  })
  scheduleBatchDuplicatesCheck()
}

watch([dateCol, noteCol, amountCol, accountCol, fromCol, toCol], buildRowsFromCsv)

// the global account is the fallback for rows without a column value; changing
// it rebuilds the CSV rows like the column mapper does, and fills the AI rows
watch(sourceAccountId, () => {
  if (csvRows.value.length) {
    buildRowsFromCsv()
  } else {
    ;[...rows.value, ...skippedRows.value].forEach(r => {
      if (r.accountId === null) r.accountId = sourceAccountId.value
    })
  }
})

// ── Duplicate detection ─────────────────────────────────────────────────────
const _dupTimers = new Map<object, ReturnType<typeof setTimeout>>()

function scheduleDuplicatesCheck(row: Row) {
  const existing = _dupTimers.get(row)
  if (existing) clearTimeout(existing)
  row.checkingDuplicates = true
  _dupTimers.set(row, setTimeout(async () => {
    _dupTimers.delete(row)
    await checkDuplicates(row)
  }, 2000))
}

let batchTimer: ReturnType<typeof setTimeout> | null = null
function scheduleBatchDuplicatesCheck() {
  if (batchTimer) clearTimeout(batchTimer)
  batchTimer = setTimeout(() => {
    batchTimer = null
    checkDuplicates()
  }, 2000)
}

onUnmounted(() => {
  if (batchTimer) clearTimeout(batchTimer)
  _dupTimers.forEach((t) => clearTimeout(t))
  _dupTimers.clear()
})

async function checkDuplicates(triggeringRow?: Row) {
  const eligible = [
    ...rows.value.map((r, i) => ({ source: 'rows' as const, i, row: r })),
    ...skippedRows.value.map((r, i) => ({ source: 'skipped' as const, i, row: r })),
  ].filter(({ row }) => row.date && row.amount && !row.updateExisting && row.kind === 'operation')

  if (!eligible.length) return

  // Capture state before reset: first-time detection and user's current selection
  const firstTimeCheck = new Set(eligible.filter(e => e.row.duplicates === null).map(e => e.row))
  const prevSelected = new Map(eligible.map(e => [e.row, e.row.selectedDuplicate]))

  if (triggeringRow) triggeringRow.checkingDuplicates = true
  try {
    const payload = eligible.map(({ row }) => ({
      date: row.date,
      amount: parseFloat(row.amount),
      type_id: row.typeId,
      note: row.note,
    }))
    const results: { index: number; matches: DuplicateMatch[] }[] = await api.post(
      '/operations/check_duplicates.json',
      { rows: payload },
    )

    const rowsWithNewMatches = new Set(
      results.flatMap(({ index }) => {
        const entry = eligible[index]
        if (!entry) return []
        return [(entry.source === 'rows' ? rows.value : skippedRows.value)[entry.i]]
      })
    )

    rows.value.forEach(r => {
      if (r.duplicates !== null && !r.updateExisting) {
        if (modalEntry.value?.row === r && !rowsWithNewMatches.has(r)) closeDuplicateModal()
        if (r.duplicates.some(d => d.kind === 'probable') && !rowsWithNewMatches.has(r)) r.selected = true
        r.duplicates = null
        r.selectedDuplicate = null
      }
    })
    skippedRows.value.forEach(r => {
      if (r.duplicates !== null && !r.updateExisting) {
        if (modalEntry.value?.row === r && !rowsWithNewMatches.has(r)) closeDuplicateModal()
        r.duplicates = null
        r.selectedDuplicate = null
      }
    })

    results.forEach(({ index, matches }) => {
      const entry = eligible[index]
      if (!entry) return
      const targetArray = entry.source === 'rows' ? rows.value : skippedRows.value
      const row = targetArray[entry.i]
      row.duplicates = matches
      const prev = prevSelected.get(entry.row)
      const preserved = prev ? matches.find(m => m.id === prev.id) : null
      row.selectedDuplicate = preserved ?? matches.find(m => m.kind === 'probable') ?? matches[0] ?? null
      if (entry.source === 'rows' && matches.some(m => m.kind === 'probable') && firstTimeCheck.has(entry.row))
        row.selected = false
    })
  } catch {
    // silently ignore duplicate check errors
  } finally {
    if (triggeringRow) triggeringRow.checkingDuplicates = false
  }
}

function onOpUpdateExistingChange(row: Row) {
  if (row.updateExisting) {
    row.selected = true
  } else {
    row.duplicates = null
    row.selectedDuplicate = null
    scheduleBatchDuplicatesCheck()
  }
}

// the row kind is editable: the bank does not know that a bonifico goes to
// another own account, so any row can become a transfer or an adjustment
// (and back) before importing
function onKindChange(row: Row) {
  if (row.kind !== 'transfer' && !row.accountId) {
    row.accountId = row.fromAccountId ?? row.toAccountId
  }
  if (row.kind !== 'operation') {
    row.duplicates = null
    row.selectedDuplicate = null
    row.updateExisting = false
  }
}

function selectDuplicate(m: DuplicateMatch) {
  if (!modalEntry.value) return
  const row = modalEntry.value.row
  row.selectedDuplicate = m
  row.updateExisting = true
  row.selected = true
}

// ── Submit ──────────────────────────────────────────────────────────────────
async function submit() {
  errors.value = []
  const selected = [
    ...rows.value.filter(r => r.selected),
    ...skippedRows.value.filter(r => r.selected),
  ]

  if (!selected.length) {
    errors.value.push('Nessuna riga selezionata.')
    return
  }
  const ops = selected.filter(r => r.kind === 'operation')
  const movements = selected.filter(r => r.kind !== 'operation')
  if (ops.some(r => !r.typeId)) {
    errors.value.push('Alcune operazioni selezionate non hanno una categoria.')
    return
  }
  if (selected.some(r => !r.userId)) {
    errors.value.push('Alcune righe selezionate non hanno un utente.')
    return
  }
  if (selected.some(r => !r.date)) {
    errors.value.push('Alcune righe selezionate non hanno la data.')
    return
  }
  if (selected.some(r => !r.amount || !Number.isFinite(Number.parseFloat(r.amount)) || Number.parseFloat(r.amount) <= 0)) {
    errors.value.push('Alcune righe selezionate non hanno un importo valido.')
    return
  }
  if (movements.some(r => r.kind === 'transfer' && (!r.fromAccountId || !r.toAccountId || r.fromAccountId === r.toAccountId))) {
    errors.value.push('Alcuni trasferimenti non hanno due conti diversi.')
    return
  }
  if (movements.some(r => r.kind === 'adjustment' && !r.accountId)) {
    errors.value.push('Alcuni aggiustamenti non hanno il conto.')
    return
  }

  submitting.value = true
  try {
    const opPayload = (r: Row) => ({
      date: r.date,
      sign: r.sign,
      amount: parseFloat(r.amount),
      type_id: r.typeId!,
      user_id: r.userId!,
      account_id: r.accountId,
      note: (accountName(r.accountId).trim() ? `${accountName(r.accountId).trim()} ` : '') + (r.note || r.rawNote),
      raw_note: r.rawNote,
    })
    const allOps: SavedOperation[] = []

    // Operations: split create vs update
    const toCreateOps = ops.filter(r => !(r.updateExisting && r.selectedDuplicate))
    const toUpdateOps = ops.filter(r => r.updateExisting && r.selectedDuplicate)

    if (toCreateOps.length) {
      const res = await operationService.bulkCreate(toCreateOps.map(opPayload))
      res.operations.forEach(op => allOps.push({ ...op, kind: 'operation', action: 'created' }))
    }

    if (toUpdateOps.length) {
      const results = await Promise.all(toUpdateOps.map(r =>
        operationService.put(r.selectedDuplicate!.id, opPayload(r))
      ))
      results.forEach(op => allOps.push({
        id: op.id,
        date: String(op.date ?? ''),
        note: op.note ?? '',
        amount: Number(op.amount),
        sign: op.sign,
        kind: 'operation',
        type: { name: (op as any).type?.name ?? '' },
        user: { name: (op as any).user?.name ?? '' },
        action: 'updated',
      }))
    }

    // Transfers and adjustments go through the transfers endpoint
    const movementPayload = (r: Row): TransferPayload => {
      const base = {
        date: r.date,
        amount: parseFloat(r.amount),
        note: r.note || r.rawNote,
        user_id: r.userId!,
      }
      if (r.kind === 'transfer') {
        return { ...base, from_account_id: r.fromAccountId, to_account_id: r.toAccountId, type_id: r.typeId }
      }
      // adjustment: a one-side row; a category would make it an operation
      return r.sign === '-'
        ? { ...base, from_account_id: r.accountId, to_account_id: null, type_id: null }
        : { ...base, from_account_id: null, to_account_id: r.accountId, type_id: null }
    }
    const created = await Promise.all(movements.map(r => transferService.post(movementPayload(r))))
    created.forEach((t, i) => allOps.push({
      id: t.id,
      date: t.date,
      note: t.note ?? '',
      amount: Number(t.amount),
      sign: movements[i].kind === 'transfer' ? '↔' : movements[i].sign,
      kind: movements[i].kind,
      type: t.type ?? null,
      user: t.user ?? null,
      action: 'created',
    }))

    savedResult.value = { operations: allOps }
  } catch {
    errors.value.push("Errore durante l'importazione. Riprova.")
  } finally {
    submitting.value = false
  }
}

const selectedCount = computed(() =>
  rows.value.filter(r => r.selected).length + skippedRows.value.filter(r => r.selected).length)
const probableCount = computed(() =>
  [...rows.value, ...skippedRows.value].filter(r => r.duplicates?.some(d => d.kind === 'probable')).length)
const possibleCount = computed(() =>
  [...rows.value, ...skippedRows.value].filter(r => r.duplicates?.some(d => d.kind === 'possible') && !r.duplicates.some(d => d.kind === 'probable')).length)
const importLabel = computed(() => {
  return `${selectedCount.value} movimenti`
})
const hasAnything = computed(() =>
  rows.value.length > 0 || skippedRows.value.length > 0)

defineExpose({
  rows,
  skippedRows,
  skippedOpen,
  modalEntry,
  sourceAccountId,
  accountCol,
  fromCol,
  toCol,
  applyDetection,
  onKindChange,
  checkDuplicates,
  scheduleDuplicatesCheck,
  onOpUpdateExistingChange,
  openDuplicateModal,
  closeDuplicateModal,
  selectDuplicate,
  submit,
})
</script>

<template>
  <div>
    <h1>Importa operazioni</h1>

    <template v-if="!savedResult">
    <div class="alert alert-info">
      <strong>Come funziona</strong>
      <ol class="mb-0 mt-1">
        <li>Carica uno <strong>screenshot, PDF</strong> o <strong>CSV</strong> dell'estratto conto.</li>
        <li>Le transazioni vengono estratte automaticamente, con categoria assegnata.</li>
        <li>I movimenti interni al conto (trasferimenti tra spazi o sotto-conti dello stesso istituto) vengono scartati automaticamente e nascosti in un pannello collassato in fondo alla pagina, da cui puoi comunque recuperarli.</li>
        <li>
          Viene eseguito un controllo automatico dei duplicati su ogni riga:
          <ul class="mt-1">
            <li>
              <span class="badge bg-warning text-dark">Probabile duplicato</span> —
              stessa categoria <strong>e</strong> importo simile (≤ €2) <strong>e</strong> data uguale o al più 1 giorno successiva:
              la riga viene <strong>deselezionata</strong>.
            </li>
            <li>
              <span class="badge bg-info text-dark">Da verificare</span> — uno dei seguenti casi, con data entro 2 giorni successivi:
              <ul class="mt-1">
                <li>Nota simile <strong>e</strong> importo simile (≤ €2).</li>
                <li>Stessa categoria <strong>e</strong> importo simile (≤ €2).</li>
                <li>Importo <strong>identico</strong> (nessun altro vincolo).</li>
              </ul>
              La riga rimane selezionata ma è evidenziata per una verifica manuale.
            </li>
            <li>Possono essere trovati più record esistenti. Clicca <strong>"Confronta"</strong> per vederli tutti e scegliere quale aggiornare.</li>
            <li>Spunta <strong>"aggiorna"</strong> accanto all'avviso per <em>aggiornare</em> il record selezionato invece di crearne uno nuovo.</li>
          </ul>
        </li>
        <li>Controlla l'anteprima, modifica i campi necessari, seleziona le righe da salvare.</li>
        <li>Clicca <strong>Importa</strong> per salvare le righe selezionate.</li>
      </ol>
    </div>

    <div v-if="errors.length" class="alert alert-danger">
      <p v-for="e in errors" :key="e" class="mb-0">{{ e }}</p>
    </div>

    <div class="row mb-3">
      <label for="csv-file" class="col-sm-2 col-form-label">File</label>
      <div class="col-sm-10">
        <input id="csv-file" type="file" accept=".csv,.txt,.png,.jpg,.jpeg,.gif,.webp,.pdf"
          class="form-control" :disabled="extracting" @change="onFile" />
        <small class="text-muted">Immagine (PNG/JPG/WebP), PDF o CSV.</small>
      </div>
    </div>

    <div v-if="extracting" class="text-muted mb-3">
      <span class="spinner-border spinner-border-sm me-2" role="status"></span>
      Estrazione in corso…
    </div>

    <div v-if="skippedRows.length > 0 && !extracting" class="alert alert-secondary py-2 mb-3">
      <small>
        {{ skippedRows.length }} {{ skippedRows.length === 1 ? 'movimento interno' : 'movimenti interni' }}
        al conto {{ skippedRows.length === 1 ? 'scartato' : 'scartati' }} automaticamente.
        Puoi recuperarli dalla sezione in fondo alla pagina.
      </small>
    </div>

    <!-- CSV column mapper -->
    <template v-if="showColMapper && headers.length">
      <h5 class="mt-3">Mappa colonne CSV</h5>
      <div class="row mb-2">
        <label for="col-date" class="col-sm-2 col-form-label">Data</label>
        <div class="col-sm-4">
          <select id="col-date" v-model.number="dateCol" class="form-control">
            <option v-for="(h, i) in headers" :key="i" :value="i">{{ h }}</option>
          </select>
        </div>
      </div>
      <div class="row mb-2">
        <label for="col-note" class="col-sm-2 col-form-label">Nota</label>
        <div class="col-sm-4">
          <select id="col-note" v-model.number="noteCol" class="form-control">
            <option v-for="(h, i) in headers" :key="i" :value="i">{{ h }}</option>
          </select>
        </div>
      </div>
      <div class="row mb-2">
        <label for="col-amount" class="col-sm-2 col-form-label">Importo</label>
        <div class="col-sm-4">
          <select id="col-amount" v-model.number="amountCol" class="form-control">
            <option v-for="(h, i) in headers" :key="i" :value="i">{{ h }}</option>
          </select>
        </div>
      </div>
      <div class="row mb-2">
        <label for="col-account" class="col-sm-2 col-form-label">Conto</label>
        <div class="col-sm-4">
          <select id="col-account" v-model.number="accountCol" class="form-control">
            <option :value="null">— nessuna —</option>
            <option v-for="(h, i) in headers" :key="i" :value="i">{{ h }}</option>
          </select>
        </div>
        <div class="col-sm-6 col-form-label">
          <small class="text-muted">Riconosciuto per nome o IBAN; se vuoto vale il conto qui sotto.</small>
        </div>
      </div>
      <div class="row mb-2">
        <label for="col-from" class="col-sm-2 col-form-label">Da conto</label>
        <div class="col-sm-4">
          <select id="col-from" v-model.number="fromCol" class="form-control">
            <option :value="null">— nessuna —</option>
            <option v-for="(h, i) in headers" :key="i" :value="i">{{ h }}</option>
          </select>
        </div>
      </div>
      <div class="row mb-3">
        <label for="col-to" class="col-sm-2 col-form-label">A conto</label>
        <div class="col-sm-4">
          <select id="col-to" v-model.number="toCol" class="form-control">
            <option :value="null">— nessuna —</option>
            <option v-for="(h, i) in headers" :key="i" :value="i">{{ h }}</option>
          </select>
        </div>
        <div class="col-sm-6 col-form-label">
          <small class="text-muted">Con Da e A valorizzati la riga diventa un trasferimento.</small>
        </div>
      </div>
    </template>

    <template v-if="hasAnything">
      <!-- Global fill-all -->
      <div class="card mb-3">
        <div class="card-body py-2">
          <div class="row g-2 align-items-center">
            <div class="col-auto"><small class="text-muted fw-semibold">Applica a tutte:</small></div>
            <div class="col-sm-2">
              <select id="import-account" v-model.number="sourceAccountId" class="form-control form-control-sm">
                <option :value="null">— conto —</option>
                <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
              </select>
            </div>
            <div class="col-sm-3">
              <select v-model.number="globalTypeId" class="form-control form-control-sm" @change="applyGlobalType">
                <option :value="null">— categoria —</option>
                <option v-for="t in types" :key="t.id" :value="t.id">{{ t.name }}</option>
              </select>
            </div>
            <div class="col-sm-3">
              <select v-model.number="globalUserId" class="form-control form-control-sm" @change="applyGlobalUser">
                <option :value="null">— utente —</option>
                <option v-for="u in users" :key="u.id" :value="u.id">{{ u.name }}</option>
              </select>
            </div>
            <div class="col-auto ms-auto">
              <span class="badge bg-primary me-1">{{ selectedCount }} selezionate</span>
              <span v-if="probableCount" class="badge bg-warning text-dark me-1">{{ probableCount }} probabili duplicati</span>
              <span v-if="possibleCount" class="badge bg-info text-dark me-1">{{ possibleCount }} da verificare</span>
            </div>
          </div>
        </div>
      </div>

      <!-- Operations table -->
      <template v-if="rows.length">
        <h5>Operazioni</h5>
        <div class="table-responsive mb-3">
          <table class="table table-sm table-bordered align-middle">
            <thead class="table-light">
              <tr>
                <th style="width:2rem">
                  <input type="checkbox" class="form-check-input"
                    :checked="rows.every(r => r.selected)"
                    :indeterminate="rows.some(r => r.selected) && !rows.every(r => r.selected)"
                    @change="rows.forEach(r => r.selected = ($event.target as HTMLInputElement).checked)" />
                </th>
                <th>Tipo</th>
                <th>Data</th>
                <th>Nota</th>
                <th>Conti</th>
                <th style="width:4rem">Segno</th>
                <th style="width:7rem">Importo</th>
                <th>Categoria</th>
                <th>Utente</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(row, i) in rows" :key="i" :class="{ 'table-success': row.updateExisting, 'table-warning': !row.updateExisting && row.duplicates?.some(d => d.kind === 'probable'), 'table-info': !row.updateExisting && row.duplicates?.some(d => d.kind === 'possible') && !row.duplicates?.some(d => d.kind === 'probable'), 'opacity-50': !row.selected }">
                <td class="text-center">
                  <input type="checkbox" class="form-check-input" v-model="row.selected" />
                </td>
                <td>
                  <select v-model="row.kind" class="form-control form-control-sm" @change="() => onKindChange(row)">
                    <option value="operation">Operazione</option>
                    <option value="transfer">Trasferimento</option>
                    <option value="adjustment">Aggiustamento</option>
                  </select>
                </td>
                <td>
                  <input v-model="row.date" type="date" class="form-control form-control-sm"
                    @change="() => scheduleDuplicatesCheck(row)" />
                  <span v-if="!row.date" class="badge bg-warning text-dark mt-1">data mancante</span>
                </td>
                <td>
                  <input v-model="row.note" type="text" class="form-control form-control-sm" />
                  <input type="hidden" :value="row.rawNote" />
                </td>
                <td>
                  <template v-if="row.kind === 'transfer'">
                    <select v-model.number="row.fromAccountId" class="form-control form-control-sm mb-1">
                      <option :value="null">— da —</option>
                      <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
                    </select>
                    <select v-model.number="row.toAccountId" class="form-control form-control-sm">
                      <option :value="null">— a —</option>
                      <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
                    </select>
                  </template>
                  <select v-else v-model.number="row.accountId" class="form-control form-control-sm">
                    <option :value="null">—</option>
                    <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
                  </select>
                </td>
                <td>
                  <select v-if="row.kind !== 'transfer'" v-model="row.sign" class="form-control form-control-sm"
                    :class="row.sign === '-' ? 'text-danger' : 'text-success'">
                    <option value="-">−</option>
                    <option value="+">+</option>
                  </select>
                  <span v-else class="text-muted">↔</span>
                </td>
                <td>
                  <input v-model="row.amount" type="number" step="0.01" min="0"
                    class="form-control form-control-sm" @change="() => scheduleDuplicatesCheck(row)" />
                  <span v-if="!row.amount" class="badge bg-warning text-dark mt-1">importo mancante</span>
                </td>
                <td>
                  <select v-if="row.kind !== 'adjustment'" v-model.number="row.typeId" class="form-control form-control-sm"
                    @change="() => scheduleDuplicatesCheck(row)">
                    <option :value="null">—</option>
                    <option v-for="t in types" :key="t.id" :value="t.id">{{ t.name }}</option>
                  </select>
                  <span v-else class="text-muted small">non ammessa</span>
                  <small v-if="row.kind === 'operation' && row.date" class="d-block mt-1 d-flex align-items-center gap-2 flex-wrap">
                    <template v-if="row.duplicates?.length || row.selectedDuplicate">
                      <span v-if="row.duplicates?.some(d => d.kind === 'probable')" class="badge bg-warning text-dark">
                        Probabile duplicato<span v-if="row.duplicates!.length > 1"> ({{ row.duplicates!.length }})</span>
                      </span>
                      <span v-else-if="row.duplicates?.length" class="badge bg-info text-dark">
                        Da verificare<span v-if="row.duplicates!.length > 1"> ({{ row.duplicates!.length }})</span>
                      </span>
                      <span v-else class="badge bg-secondary">Collegato</span>
                      <span class="text-muted">{{ currency(row.selectedDuplicate?.amount) }} – {{ row.selectedDuplicate?.note }}</span>
                    </template>
                    <button type="button" class="btn btn-outline-secondary btn-sm py-0 px-1"
                      :disabled="row.checkingDuplicates" @click="openDuplicateModal(row)">Confronta</button>
                    <label v-if="row.duplicates?.length || row.selectedDuplicate" class="d-inline-flex align-items-center gap-1">
                      <input type="checkbox" class="form-check-input"
                        v-model="row.updateExisting"
                        @change="onOpUpdateExistingChange(row)" />
                      <span>aggiorna</span>
                    </label>
                  </small>
                </td>
                <td>
                  <select v-model.number="row.userId" class="form-control form-control-sm">
                    <option :value="null">—</option>
                    <option v-for="u in users" :key="u.id" :value="u.id">{{ u.name }}</option>
                  </select>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </template>

      <!-- Movimenti interni scartati -->
      <template v-if="skippedRows.length > 0">
        <hr />
        <button type="button" class="btn btn-link p-0 text-secondary mb-2"
          @click="skippedOpen = !skippedOpen">
          {{ skippedOpen ? '▾' : '▸' }}
          {{ skippedRows.length }} {{ skippedRows.length === 1 ? 'movimento interno scartato' : 'movimenti interni scartati' }}
          <span v-if="skippedRows.some(r => r.selected)" class="badge bg-primary ms-1">
            {{ skippedRows.filter(r => r.selected).length }} selezionati
          </span>
        </button>
        <div v-if="skippedOpen" class="table-responsive mb-3">
          <p class="text-muted small mb-2">
            Questi movimenti sono stati classificati come interni al conto (es. trasferimenti tra spazi dello stesso istituto).
            Seleziona quelli che vuoi importare comunque e assegna una categoria.
          </p>
          <table class="table table-sm table-bordered align-middle">
            <thead class="table-light">
              <tr>
                <th style="width:2rem">
                  <input type="checkbox" class="form-check-input"
                    :checked="skippedRows.length > 0 && skippedRows.every(r => r.selected)"
                    :indeterminate="skippedRows.some(r => r.selected) && !skippedRows.every(r => r.selected)"
                    @change="skippedRows.forEach(r => r.selected = ($event.target as HTMLInputElement).checked)" />
                </th>
                <th>Data</th>
                <th>Nota</th>
                <th style="width:4rem">Segno</th>
                <th style="width:7rem">Importo</th>
                <th>Categoria</th>
                <th>Utente</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(row, i) in skippedRows" :key="i" :class="{ 'table-success': row.updateExisting, 'table-warning': !row.updateExisting && row.duplicates?.some(d => d.kind === 'probable'), 'table-info': !row.updateExisting && row.duplicates?.some(d => d.kind === 'possible') && !row.duplicates?.some(d => d.kind === 'probable'), 'opacity-50': !row.selected }">
                <td class="text-center">
                  <input type="checkbox" class="form-check-input" v-model="row.selected" />
                </td>
                <td>
                  <input v-model="row.date" type="date" class="form-control form-control-sm"
                    @change="() => scheduleDuplicatesCheck(row)" />
                </td>
                <td>
                  <input v-model="row.note" type="text" class="form-control form-control-sm" />
                  <input type="hidden" :value="row.rawNote" />
                </td>
                <td>
                  <select v-model="row.sign" class="form-control form-control-sm"
                    :class="row.sign === '-' ? 'text-danger' : 'text-success'">
                    <option value="-">−</option>
                    <option value="+">+</option>
                  </select>
                </td>
                <td>
                  <input v-model="row.amount" type="number" step="0.01" min="0"
                    class="form-control form-control-sm" @change="() => scheduleDuplicatesCheck(row)" />
                </td>
                <td>
                  <select v-model.number="row.typeId" class="form-control form-control-sm"
                    @change="() => scheduleDuplicatesCheck(row)">
                    <option :value="null">—</option>
                    <option v-for="t in types" :key="t.id" :value="t.id">{{ t.name }}</option>
                  </select>
                  <small v-if="row.date" class="d-block mt-1 d-flex align-items-center gap-2 flex-wrap">
                    <template v-if="row.duplicates?.length || row.selectedDuplicate">
                      <span v-if="row.duplicates?.some(d => d.kind === 'probable')" class="badge bg-warning text-dark">
                        Probabile duplicato<span v-if="row.duplicates!.length > 1"> ({{ row.duplicates!.length }})</span>
                      </span>
                      <span v-else-if="row.duplicates?.length" class="badge bg-info text-dark">
                        Da verificare<span v-if="row.duplicates!.length > 1"> ({{ row.duplicates!.length }})</span>
                      </span>
                      <span v-else class="badge bg-secondary">Collegato</span>
                      <span class="text-muted">{{ currency(row.selectedDuplicate?.amount) }} – {{ row.selectedDuplicate?.note }}</span>
                    </template>
                    <button type="button" class="btn btn-outline-secondary btn-sm py-0 px-1"
                      :disabled="row.checkingDuplicates" @click="openDuplicateModal(row)">Confronta</button>
                    <label v-if="row.duplicates?.length || row.selectedDuplicate" class="d-inline-flex align-items-center gap-1">
                      <input type="checkbox" class="form-check-input"
                        v-model="row.updateExisting"
                        @change="onOpUpdateExistingChange(row)" />
                      <span>aggiorna</span>
                    </label>
                  </small>
                </td>
                <td>
                  <select v-model.number="row.userId" class="form-control form-control-sm">
                    <option :value="null">—</option>
                    <option v-for="u in users" :key="u.id" :value="u.id">{{ u.name }}</option>
                  </select>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </template>

      <div class="mt-4 pt-3 border-top">
        <button class="btn btn-primary"
          :disabled="submitting || !selectedCount"
          @click="submit">
          {{ submitting ? 'Importazione…' : `Importa ${importLabel}` }}
        </button>
        <router-link to="/operations" class="btn btn-secondary ms-2">Annulla</router-link>
      </div>
    </template>

    </template> <!-- end v-if="!savedResult" -->

    <!-- ── Riepilogo post-salvataggio ───────────────────────────────────────── -->
    <template v-if="savedResult">
      <div class="alert alert-success mt-3">
        Importazione completata:
        <strong>{{ savedResult.operations.length }} movimenti</strong>
        salvati.
      </div>

      <template v-if="savedResult.operations.length">
        <h5>Movimenti salvati</h5>
        <table class="table table-sm table-bordered mb-3">
          <thead class="table-light">
            <tr><th>Data</th><th>Nota</th><th>Importo</th><th>Categoria</th><th>Utente</th><th>Azione</th><th></th></tr>
          </thead>
          <tbody>
            <tr v-for="op in savedResult.operations" :key="op.id">
              <td>{{ op.date }}</td>
              <td>{{ op.note }}</td>
              <td :class="op.sign === '-' ? 'text-danger' : 'text-success'">
                {{ op.sign === '↔' ? '↔' : op.sign === '-' ? '−' : '+' }}{{ currency(op.amount) }}
              </td>
              <td>{{ op.type?.name ?? '—' }}</td>
              <td>{{ op.user?.name ?? '—' }}</td>
              <td>
                <span :class="op.action === 'updated' ? 'badge bg-warning text-dark' : 'badge bg-success'">
                  {{ op.action === 'updated' ? 'aggiornata' : 'creata' }}
                </span>
              </td>
              <td><router-link :to="op.kind === 'operation' ? `/operations/${op.id}` : `/transfers/${op.id}`">dettaglio</router-link></td>
            </tr>
          </tbody>
        </table>
      </template>

      <router-link to="/operations" class="btn btn-primary me-2">Vai alle operazioni</router-link>
      <button class="btn btn-secondary" @click="savedResult = null">Nuova importazione</button>
    </template>

    <!-- ── Modale confronto duplicati ──────────────────────────────────────── -->
    <Teleport to="body">
      <div v-if="modalEntry" class="modal d-block" tabindex="-1" @click.self="closeDuplicateModal">
        <div class="modal-dialog modal-lg">
          <div class="modal-content">
            <div class="modal-header">
              <h5 class="modal-title">
                <span v-if="modalEntry.row.duplicates?.length"
                  :class="(modalEntry.row.duplicates?.some(d => d.kind === 'probable') ?? false) ? 'badge bg-warning text-dark me-2' : 'badge bg-info text-dark me-2'">
                  {{ (modalEntry.row.duplicates?.some(d => d.kind === 'probable') ?? false) ? 'Probabile duplicato' : 'Da verificare' }}
                </span>
                Confronto — {{ (modalEntry.row.duplicates?.length ?? 0) + (modalEntry.contextualMatches?.length ?? 0) }} {{ ((modalEntry.row.duplicates?.length ?? 0) + (modalEntry.contextualMatches?.length ?? 0)) === 1 ? 'record trovato' : 'record trovati' }}
              </h5>
              <button type="button" class="btn-close" @click="closeDuplicateModal"></button>
            </div>
            <div class="modal-body">
              <!-- Da importare -->
              <p class="fw-semibold mb-1">Da importare</p>
              <table class="table table-sm table-bordered mb-4">
                <tbody>
                  <tr>
                    <td class="text-muted" style="width:25%">Data</td>
                    <td>{{ modalEntry.row.date }}</td>
                  </tr>
                  <tr>
                    <td class="text-muted">Importo</td>
                    <td>
                      <span :class="modalEntry.row.sign === '-' ? 'text-danger' : 'text-success'">
                        {{ modalEntry.row.sign === '-' ? '−' : '+' }}{{ currency(modalEntry.row.amount) }}
                      </span>
                    </td>
                  </tr>
                  <tr>
                    <td class="text-muted">Nota</td>
                    <td>{{ modalEntry.row.note }}</td>
                  </tr>
                  <tr>
                    <td class="text-muted">Categoria</td>
                    <td>{{ types.find(t => t.id === modalEntry!.row.typeId)?.name ?? '—' }}</td>
                  </tr>
                  <tr>
                    <td class="text-muted">Utente</td>
                    <td>{{ users.find(u => u.id === modalEntry!.row.userId)?.name ?? '—' }}</td>
                  </tr>
                </tbody>
              </table>

              <!-- Record trovati -->
              <p class="fw-semibold mb-1">Record già presenti</p>
              <table class="table table-sm table-bordered">
                <thead class="table-light">
                  <tr>
                    <th style="width:2rem"></th>
                    <th style="width:7rem">Tipo</th>
                    <th>Data</th>
                    <th>Importo</th>
                    <th>Nota</th>
                    <th>Categoria</th>
                    <th>Utente</th>
                  </tr>
                </thead>
                <tbody>
                  <tr v-for="m in (modalEntry.row.duplicates ?? [])" :key="m.id"
                      :class="{ 'table-warning': m.kind === 'probable', 'table-info': m.kind === 'possible' }">
                    <td class="text-center">
                      <input type="radio"
                        class="form-check-input"
                        :checked="modalEntry.row.selectedDuplicate?.id === m.id && modalEntry.row.updateExisting"
                        @change="selectDuplicate(m)" />
                    </td>
                    <td>
                      <span v-if="m.kind === 'probable'" class="badge bg-warning text-dark">Probabile</span>
                      <span v-else-if="m.kind === 'possible'" class="badge bg-info text-dark">Possibile</span>
                      <span v-else class="badge bg-secondary">Stesso mese</span>
                    </td>
                    <td>{{ m.date }}</td>
                    <td>
                      <span v-if="m.sign" :class="m.sign === '-' ? 'text-danger' : 'text-success'">
                        {{ m.sign === '-' ? '−' : '+' }}{{ currency(m.amount) }}
                      </span>
                      <span v-else class="text-danger">−{{ currency(m.amount) }}</span>
                    </td>
                    <td>{{ m.note }}</td>
                    <td>{{ m.type_name ?? '—' }}</td>
                    <td>{{ m.user_name ?? '—' }}</td>
                  </tr>
                  <tr v-if="modalEntry.loadingContextual">
                    <td colspan="7" class="text-center text-muted small py-2">
                      <span class="spinner-border spinner-border-sm me-1"></span>Ricerca nel mese in corso…
                    </td>
                  </tr>
                  <tr v-for="m in (modalEntry.contextualMatches ?? [])" :key="'ctx-' + m.id">
                    <td class="text-center">
                      <input type="radio"
                        class="form-check-input"
                        :checked="modalEntry.row.selectedDuplicate?.id === m.id && modalEntry.row.updateExisting"
                        @change="selectDuplicate(m)" />
                    </td>
                    <td><span class="badge bg-secondary">Stesso mese</span></td>
                    <td>{{ m.date }}</td>
                    <td>
                      <span v-if="m.sign" :class="m.sign === '-' ? 'text-danger' : 'text-success'">
                        {{ m.sign === '-' ? '−' : '+' }}{{ currency(m.amount) }}
                      </span>
                      <span v-else class="text-danger">−{{ currency(m.amount) }}</span>
                    </td>
                    <td>{{ m.note }}</td>
                    <td>{{ m.type_name ?? '—' }}</td>
                    <td>{{ m.user_name ?? '—' }}</td>
                  </tr>
                </tbody>
              </table>
            </div>
            <div class="modal-footer">
              <label class="d-flex align-items-center gap-2 me-auto">
                <input type="checkbox" class="form-check-input"
                  v-model="modalEntry.row.updateExisting"
                  @change="onOpUpdateExistingChange(modalEntry!.row)" />
                <span>Aggiorna il record selezionato con i dati da importare</span>
              </label>
              <button type="button" class="btn btn-secondary" @click="closeDuplicateModal">Chiudi</button>
            </div>
          </div>
        </div>
      </div>
      <div v-if="modalEntry" class="modal-backdrop fade show"></div>
    </Teleport>
  </div>
</template>
