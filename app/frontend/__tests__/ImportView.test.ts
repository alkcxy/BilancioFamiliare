import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { nextTick } from 'vue'
import ImportView from '../views/operations/ImportView.vue'

const mocks = vi.hoisted(() => ({
  bulkCreate: vi.fn(),
  opPut: vi.fn(),
  apiPost: vi.fn(),
  transferPost: vi.fn(),
}))

vi.mock('vue-router', () => ({
  useRouter: () => ({ push: vi.fn() }),
}))

vi.mock('../stores/auth', () => ({
  useAuthStore: () => ({ currentUser: { id: 1, name: 'Tester' }, token: 'tok' }),
}))

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([{ id: 1, name: 'Spesa alimentare' }]) },
}))

vi.mock('../services/userService', () => ({
  userService: { getList: () => Promise.resolve([{ id: 1, name: 'Tester' }]) },
}))

vi.mock('../services/accountService', () => ({
  accountService: {
    getList: () => Promise.resolve([
      { id: 7, name: 'Conto UniCredit', kind: 'bank' },
      { id: 9, name: 'Cassa contanti', kind: 'cash' },
    ]),
  },
}))

vi.mock('../services/operationService', () => ({
  operationService: { bulkCreate: mocks.bulkCreate, put: mocks.opPut },
}))

vi.mock('../services/transferService', () => ({
  transferService: { post: mocks.transferPost },
}))

vi.mock('../lib/api', () => ({
  api: { post: mocks.apiPost },
}))

type DuplicateMatch = {
  id: number; amount: number; date: string; note: string; kind: 'probable' | 'possible' | 'contextual'
  sign?: string; type_name?: string | null; user_name?: string | null
}
type Row = {
  date: string; note: string; rawNote: string; kind: 'operation' | 'transfer' | 'adjustment'
  sign: '+' | '-'; amount: string
  accountId: number | null; fromAccountId: number | null; toAccountId: number | null
  typeId: number | null; userId: number | null; selected: boolean
  duplicates: DuplicateMatch[] | null; selectedDuplicate: DuplicateMatch | null
  updateExisting: boolean; checkingDuplicates: boolean
}
function makeRow(note = 'Esselunga', overrides: Partial<Row> = {}): Row {
  return {
    date: '2024-01-15', note, rawNote: note, kind: 'operation', sign: '-', amount: '42.50',
    accountId: null, fromAccountId: null, toAccountId: null,
    typeId: 1, userId: 1, selected: true, duplicates: null, selectedDuplicate: null,
    updateExisting: false, checkingDuplicates: false, ...overrides,
  }
}

const DUPLICATE: DuplicateMatch = {
  id: 77, amount: 42.5, date: '2024-01-15', note: 'existing', kind: 'probable',
  sign: '-', type_name: 'Spesa alimentare', user_name: 'Tester',
}

async function mountView() {
  const wrapper = mount(ImportView, {
    global: { stubs: { RouterLink: { template: '<a><slot /></a>' } } },
  })
  await flushPromises()
  return wrapper
}

describe('ImportView', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.apiPost.mockResolvedValue([])
    mocks.bulkCreate.mockResolvedValue({
      created: 1,
      operations: [{ id: 1, date: '2024-01-15', note: 'Normal row', amount: 42.5, sign: '-', type: { name: 'Spesa alimentare' }, user: { name: 'Tester' } }],
    })
    mocks.opPut.mockResolvedValue({ id: 77, date: '2024-01-15', note: 'Duplicate row', amount: 42.5, sign: '-', type: { name: 'Spesa alimentare' }, user: { name: 'Tester' } })
    mocks.transferPost.mockResolvedValue({ id: 5, date: '2024-01-15', note: 'Bonifico', amount: 42.5, type: null, user: { name: 'Tester' } })
  })

  // ── applyDetection ─────────────────────────────────────────────────────────

  describe('applyDetection', () => {
    it('deselects rows whose note starts with "Da " but names no own account', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Da BancaSella')
      vm.rows.push(row, makeRow('Esselunga'))
      vm.applyDetection(row)
      await nextTick()
      expect(row.selected).toBe(false)
      expect(row.kind).toBe('operation')
      expect(vm.rows[1].selected).toBe(true)
    })

    it('turns a "da <own account>" note into a transfer into the row account', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('da Cassa contanti', { accountId: 7 })
      vm.rows.push(row)
      vm.applyDetection(row)
      await nextTick()
      expect(row.kind).toBe('transfer')
      expect(row.fromAccountId).toBe(9)
      expect(row.toAccountId).toBe(7)
      expect(row.selected).toBe(true)
    })

    it('turns an "a <own account>" note into a transfer out of the row account', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('A Cassa contanti', { accountId: 7 })
      vm.rows.push(row)
      vm.applyDetection(row)
      await nextTick()
      expect(row.kind).toBe('transfer')
      expect(row.fromAccountId).toBe(7)
      expect(row.toAccountId).toBe(9)
    })

    it('does not touch rows that do not match the internal transfer pattern', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Amazon')
      const dasani = makeRow('Dasani acqua')
      vm.rows.push(row, dasani)
      vm.applyDetection(row)
      vm.applyDetection(dasani)
      await nextTick()
      expect(row.selected).toBe(true)
      expect(row.kind).toBe('operation')
      expect(dasani.selected).toBe(true)
    })

    it('prefers the explicit from/to columns over the note', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.fromCol = 0
      vm.toCol = 1
      const row = makeRow('da Cassa contanti', { accountId: 7 })
      vm.rows.push(row)
      vm.applyDetection(row, ['Conto UniCredit', 'Cassa contanti'])
      await nextTick()
      expect(row.kind).toBe('transfer')
      expect(row.fromAccountId).toBe(7)
      expect(row.toAccountId).toBe(9)
    })
  })

  // ── checkDuplicates — updateExisting exclusion ────────────────────────────

  describe('checkDuplicates', () => {
    it('excludes rows with updateExisting=true from the API payload', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row'),
        makeRow('Linked row', { updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.checkDuplicates()
      const sentRows = mocks.apiPost.mock.calls[0][1].rows
      expect(sentRows).toHaveLength(1)
    })

    it('does not clear the duplicates of a row with updateExisting=true', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row'),
        makeRow('Linked row', { updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[1].duplicates).toEqual([DUPLICATE])
      expect(vm.rows[1].selectedDuplicate).toEqual(DUPLICATE)
    })

    it('sets duplicates and selectedDuplicate from API response', async () => {
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [DUPLICATE] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga'))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[0].duplicates).toEqual([DUPLICATE])
      expect(vm.rows[0].selectedDuplicate).toEqual(DUPLICATE)
    })

    it('auto-selects probable match as selectedDuplicate when multiple matches exist', async () => {
      const possibleMatch: DuplicateMatch = { ...DUPLICATE, id: 88, kind: 'possible' }
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [possibleMatch, DUPLICATE] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga'))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[0].duplicates).toHaveLength(2)
      expect(vm.rows[0].selectedDuplicate?.id).toBe(77) // DUPLICATE (probable)
    })

    it('deselects row when probable duplicate is found', async () => {
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [DUPLICATE] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga', { selected: true }))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[0].selected).toBe(false)
    })

    it('does not deselect row when only possible duplicate is found', async () => {
      const possibleMatch: DuplicateMatch = { ...DUPLICATE, kind: 'possible' }
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [possibleMatch] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga', { selected: true }))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[0].selected).toBe(true)
    })

    it('does not re-deselect row on re-check if user already reviewed the probable duplicate', async () => {
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [DUPLICATE] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      // Row already has duplicates set (simulates having been through a previous check)
      vm.rows.push(makeRow('Esselunga', { selected: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }))
      // User manually re-selected the row after dismissing the duplicate
      vm.rows[0].selected = true
      // A re-check fires (e.g. another row changed)
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[0].selected).toBe(true)
    })

    it('preserves selectedDuplicate across re-checks when the same match is still returned', async () => {
      const alt: DuplicateMatch = { ...DUPLICATE, id: 99 }
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [DUPLICATE, alt] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      // Row already reviewed: user had chosen alt (id=99) instead of the probable (id=77)
      vm.rows.push(makeRow('Esselunga', { duplicates: [DUPLICATE, alt], selectedDuplicate: alt }))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.rows[0].selectedDuplicate?.id).toBe(99)
    })

    it('includes skippedRows in the duplicate check payload', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Normal row'))
      vm.skippedRows.push(makeRow('Internal transfer'))
      await vm.checkDuplicates()
      const sentRows = mocks.apiPost.mock.calls[0][1].rows
      expect(sentRows).toHaveLength(2)
    })

    it('assigns duplicates to skippedRows entries from API response', async () => {
      mocks.apiPost.mockResolvedValue([{ index: 1, matches: [{ ...DUPLICATE, kind: 'possible' }] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Normal row'))
      vm.skippedRows.push(makeRow('Internal transfer'))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.skippedRows[0].duplicates).toHaveLength(1)
      expect(vm.skippedRows[0].duplicates[0].kind).toBe('possible')
    })

    it('never auto-selects or auto-deselects skipped rows regardless of duplicate kind', async () => {
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [DUPLICATE] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.skippedRows.push(makeRow('Internal transfer', { selected: false }))
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.skippedRows[0].selected).toBe(false)
      expect(vm.skippedRows[0].duplicates).toHaveLength(1)
    })

    it('closes the modal when checkDuplicates clears duplicates of the currently shown row', async () => {
      mocks.apiPost.mockResolvedValue([])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE })
      vm.rows.push(row)
      await vm.openDuplicateModal(row)
      await flushPromises()
      expect(vm.modalEntry).not.toBeNull()
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.modalEntry).toBeNull()
    })

    it('closes the modal when checkDuplicates clears duplicates of a shown skipped row', async () => {
      mocks.apiPost.mockResolvedValue([])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Internal transfer', { duplicates: [{ ...DUPLICATE, kind: 'possible' }], selectedDuplicate: DUPLICATE })
      vm.skippedRows.push(row)
      await vm.openDuplicateModal(row)
      await flushPromises()
      expect(vm.modalEntry).not.toBeNull()
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.modalEntry).toBeNull()
    })

    it('keeps the modal open when the shown row still receives new matches', async () => {
      mocks.apiPost.mockResolvedValue([{ index: 0, matches: [DUPLICATE] }])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE })
      vm.rows.push(row)
      await vm.openDuplicateModal(row)
      await flushPromises()
      expect(vm.modalEntry).not.toBeNull()
      await vm.checkDuplicates()
      await nextTick()
      expect(vm.modalEntry).not.toBeNull()
    })

    it('sets row.checkingDuplicates to true only for the triggering row during the call', async () => {
      let capturedTrigger = false
      let capturedOther = false
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga'), makeRow('Altro'))
      const triggerRow = vm.rows[0] as Row
      const otherRow = vm.rows[1] as Row
      mocks.apiPost.mockImplementation(async () => {
        capturedTrigger = triggerRow.checkingDuplicates
        capturedOther = otherRow.checkingDuplicates
        return []
      })
      await vm.checkDuplicates(triggerRow)
      expect(capturedTrigger).toBe(true)
      expect(capturedOther).toBe(false)
      expect(triggerRow.checkingDuplicates).toBe(false)
    })

    it('scheduleDuplicatesCheck sets checkingDuplicates immediately and fires after 2s', async () => {
      vi.useFakeTimers()
      mocks.apiPost.mockResolvedValue([])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga'), makeRow('Altro'))
      const triggerRow = vm.rows[0] as Row
      const otherRow = vm.rows[1] as Row

      vm.scheduleDuplicatesCheck(triggerRow)
      expect(triggerRow.checkingDuplicates).toBe(true)
      expect(otherRow.checkingDuplicates).toBe(false)
      expect(mocks.apiPost).not.toHaveBeenCalled()

      await vi.runAllTimersAsync()
      expect(mocks.apiPost).toHaveBeenCalledTimes(1)
      expect(triggerRow.checkingDuplicates).toBe(false)
      vi.useRealTimers()
    })
  })

  // ── onOpUpdateExistingChange ──────────────────────────────────────────────

  describe('onOpUpdateExistingChange', () => {
    it('selects the row when updateExisting becomes true', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { selected: false, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE, updateExisting: true })
      vm.onOpUpdateExistingChange(row)
      expect(row.selected).toBe(true)
    })

    it('clears duplicates and selectedDuplicate when updateExisting becomes false', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE, updateExisting: false }))
      const row = vm.rows[0] as Row
      vm.onOpUpdateExistingChange(row)
      await nextTick()
      expect(row.duplicates).toBeNull()
      expect(row.selectedDuplicate).toBeNull()
    })

    it('triggers a debounced checkDuplicates when updateExisting becomes false', async () => {
      vi.useFakeTimers()
      mocks.apiPost.mockResolvedValue([])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE, updateExisting: false }))
      const row = vm.rows[0] as Row
      vm.onOpUpdateExistingChange(row)
      expect(mocks.apiPost).not.toHaveBeenCalled()
      await vi.runAllTimersAsync()
      expect(mocks.apiPost).toHaveBeenCalledWith('/operations/check_duplicates.json', expect.any(Object))
      vi.useRealTimers()
    })
  })

  // ── selectDuplicate ───────────────────────────────────────────────────────

  describe('selectDuplicate', () => {
    it('sets selectedDuplicate and enables updateExisting', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const secondMatch: DuplicateMatch = { ...DUPLICATE, id: 88, kind: 'possible' }
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE, secondMatch], selectedDuplicate: DUPLICATE })
      await vm.openDuplicateModal(row)
      await flushPromises()
      vm.selectDuplicate(secondMatch)
      expect(row.selectedDuplicate?.id).toBe(88)
      expect(row.updateExisting).toBe(true)
      expect(row.selected).toBe(true)
    })
  })

  // ── Duplicate comparison modal ────────────────────────────────────────────

  describe('openDuplicateModal / closeDuplicateModal', () => {
    it('sets modalEntry when openDuplicateModal is called for an operation row', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE })
      await vm.openDuplicateModal(row)
      await flushPromises()
      expect(vm.modalEntry).not.toBeNull()
      expect(vm.modalEntry.row).toEqual(row)
    })

    it('clears modalEntry when closeDuplicateModal is called', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      await vm.openDuplicateModal(makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }))
      await flushPromises()
      vm.closeDuplicateModal()
      await nextTick()
      expect(vm.modalEntry).toBeNull()
    })

    it('syncs updateExisting checkbox in modal with the row', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE, updateExisting: false })
      await vm.openDuplicateModal(row)
      await flushPromises()
      row.updateExisting = true
      vm.onOpUpdateExistingChange(row)
      expect(row.selected).toBe(true)
    })

    it('calls check_contextual and populates contextualMatches after opening', async () => {
      const contextual: DuplicateMatch = { ...DUPLICATE, id: 99, kind: 'contextual' }
      mocks.apiPost.mockResolvedValue([contextual])
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE })
      await vm.openDuplicateModal(row)
      await flushPromises()
      expect(mocks.apiPost).toHaveBeenCalledWith('/operations/check_contextual.json', expect.any(Object))
      expect(vm.modalEntry.contextualMatches).toEqual([contextual])
      expect(vm.modalEntry.loadingContextual).toBe(false)
    })

    it('excludes existing duplicate ids from the contextual request', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      const row = makeRow('Esselunga', { duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE })
      await vm.openDuplicateModal(row)
      await flushPromises()
      const payload = mocks.apiPost.mock.calls[0][1]
      expect(payload.exclude_ids).toContain(DUPLICATE.id)
    })
  })

  // ── submit: create vs update split ───────────────────────────────────────

  describe('submit', () => {
    it('calls bulkCreate only for rows without updateExisting', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row'),
        makeRow('Linked row', { updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.submit()
      await flushPromises()
      const bulkPayload: any[] = mocks.bulkCreate.mock.calls[0][0]
      expect(bulkPayload).toHaveLength(1)
      expect(bulkPayload[0].note).toBe('Normal row')
    })

    it('sends raw_note (snake_case) with the original statement description in bulkCreate and put payloads', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Nota modificata', { rawNote: 'ESSELUNGA ROMA 12345' }),
        makeRow('Linked row', { rawNote: 'COOP MILANO 999', updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.submit()
      await flushPromises()
      const bulkPayload: any[] = mocks.bulkCreate.mock.calls[0][0]
      expect(bulkPayload[0].raw_note).toBe('ESSELUNGA ROMA 12345')
      expect(bulkPayload[0].note).toBe('Nota modificata')
      expect(mocks.opPut).toHaveBeenCalledWith(77, expect.objectContaining({ raw_note: 'COOP MILANO 999' }))
    })

    it('calls operationService.put with correct id for rows with updateExisting', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row'),
        makeRow('Linked row', { updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.submit()
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith(77, expect.objectContaining({ note: 'Linked row' }))
    })

    it('uses selectedDuplicate.id (not first duplicate) when updating', async () => {
      const secondMatch: DuplicateMatch = { ...DUPLICATE, id: 88, kind: 'possible' }
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Linked row', { updateExisting: true, duplicates: [DUPLICATE, secondMatch], selectedDuplicate: secondMatch }),
      )
      await vm.submit()
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith(88, expect.any(Object))
    })

    it('sends the row account_id in bulk/put payloads, prefixing notes with its name', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row', { accountId: 9 }),
        makeRow('Linked row', { accountId: 9, updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.submit()
      await flushPromises()
      const bulkPayload: any[] = mocks.bulkCreate.mock.calls[0][0]
      expect(bulkPayload[0].account_id).toBe(9)
      expect(bulkPayload[0].note).toBe('Cassa contanti Normal row')
      expect(mocks.opPut).toHaveBeenCalledWith(77, expect.objectContaining({ account_id: 9, note: 'Cassa contanti Linked row' }))
    })

    it('sends account_id null and no note prefix when no source account is selected', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.sourceAccountId = null
      vm.rows.push(makeRow('Normal row'))
      await vm.submit()
      await flushPromises()
      const bulkPayload: any[] = mocks.bulkCreate.mock.calls[0][0]
      expect(bulkPayload[0].account_id).toBeNull()
      expect(bulkPayload[0].note).toBe('Normal row')
    })

    it('offers the accounts in the source account select', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Normal row'))
      await nextTick()
      const options = wrapper.findAll('#import-account option').map(o => o.text())
      expect(options).toContain('Conto UniCredit')
      expect(options).toContain('Cassa contanti')
    })

    it('marks created ops as action="created" and updated ops as action="updated"', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row'),
        makeRow('Linked row', { updateExisting: true, duplicates: [DUPLICATE], selectedDuplicate: DUPLICATE }),
      )
      await vm.submit()
      await flushPromises()
      const result = vm.savedResult
      const created = result.operations.find((o: any) => o.note === 'Normal row')
      const updated = result.operations.find((o: any) => o.note === 'Duplicate row')
      expect(created?.action).toBe('created')
      expect(updated?.action).toBe('updated')
    })

    it('imports a transfer row through the transfers endpoint, not bulkCreate', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(
        makeRow('Normal row'),
        makeRow('Bonifico', { kind: 'transfer', fromAccountId: 7, toAccountId: 9, typeId: null }),
      )
      await vm.submit()
      await flushPromises()
      const bulkPayload: any[] = mocks.bulkCreate.mock.calls[0][0]
      expect(bulkPayload).toHaveLength(1)
      expect(mocks.transferPost).toHaveBeenCalledTimes(1)
      expect(mocks.transferPost).toHaveBeenCalledWith(expect.objectContaining({
        from_account_id: 7, to_account_id: 9, amount: 42.5, user_id: 1, type_id: null,
      }))
      const saved = vm.savedResult.operations.find((o: any) => o.note === 'Bonifico')
      expect(saved.kind).toBe('transfer')
      expect(saved.sign).toBe('↔')
    })

    it('imports an adjustment row as a one-side movement without category', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Interessi', { kind: 'adjustment', accountId: 7, sign: '+' }))
      await vm.submit()
      await flushPromises()
      expect(mocks.bulkCreate).not.toHaveBeenCalled()
      expect(mocks.transferPost).toHaveBeenCalledWith(expect.objectContaining({
        from_account_id: null, to_account_id: 7, type_id: null, user_id: 1,
      }))
    })

    it('rejects a transfer row without two different accounts', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Bonifico', { kind: 'transfer', fromAccountId: 7, toAccountId: null }))
      await vm.submit()
      await flushPromises()
      expect(mocks.transferPost).not.toHaveBeenCalled()
      expect(mocks.bulkCreate).not.toHaveBeenCalled()
    })

    it('does not require a category for transfer rows but requires it for operations', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Senza categoria', { typeId: null }))
      await vm.submit()
      await flushPromises()
      expect(mocks.bulkCreate).not.toHaveBeenCalled()
    })

    it('rejects selected rows without a date', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Senza data', { date: '' }))
      await vm.submit()
      await flushPromises()
      expect(mocks.bulkCreate).not.toHaveBeenCalled()
      expect(mocks.transferPost).not.toHaveBeenCalled()
    })

    it('rejects selected rows without a valid amount', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Senza importo', { amount: '' }))
      await vm.submit()
      await flushPromises()
      expect(mocks.bulkCreate).not.toHaveBeenCalled()
      expect(mocks.transferPost).not.toHaveBeenCalled()
    })

    it('shows a badge on rows missing date or amount', async () => {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.rows.push(makeRow('Incompleta', { date: '', amount: '' }))
      await nextTick()
      expect(wrapper.text()).toContain('data mancante')
      expect(wrapper.text()).toContain('importo mancante')
    })
  })

  // ── extractWithAI ──────────────────────────────────────────────────────────

  describe('extractWithAI', () => {
    async function extractWith(payload: any[]) {
      const wrapper = await mountView()
      const vm = wrapper.vm as any
      vm.sourceAccountId = 7
      const fetchMock = vi.fn().mockResolvedValue({ ok: true, json: () => Promise.resolve(payload) })
      vi.stubGlobal('fetch', fetchMock)
      const file = new File(['x'], 'statement.png', { type: 'image/png' })
      const input = wrapper.find('input[type=file]')
      Object.defineProperty(input.element, 'files', { value: [file], configurable: true })
      await input.trigger('change')
      await flushPromises()
      return { wrapper, vm, fetchMock }
    }

    it('maps AI account sides to operations, transfers and skipped rows', async () => {
      const { vm, fetchMock } = await extractWith([
        { date: '2024-01-15', note: 'Esselunga', amount: '42.50', from_account: 'Conto UniCredit', to_account: null, kind: 'operation', type_name: 'Spesa alimentare' },
        { date: '2024-01-16', note: 'Stipendio', amount: '1500.00', from_account: null, to_account: 'Conto UniCredit', kind: 'operation', type_name: 'Spesa alimentare' },
        { date: '2024-01-17', note: 'A Cassa contanti', amount: '100.00', from_account: 'Conto UniCredit', to_account: 'Cassa contanti', kind: 'transfer', type_name: null },
        { date: '2024-01-18', note: 'Saldo', amount: '1000.00', from_account: null, to_account: null, kind: 'skip' },
      ])
      const form = fetchMock.mock.calls[0][1].body as FormData
      expect(form.get('account_id')).toBe('7')
      expect(vm.rows).toHaveLength(3)
      expect(vm.skippedRows).toHaveLength(1)
      // expense: from side becomes the account, sign derived
      expect(vm.rows[0]).toMatchObject({ kind: 'operation', sign: '-', accountId: 7, fromAccountId: null, toAccountId: null, typeId: 1 })
      // income: to side becomes the account, sign derived
      expect(vm.rows[1]).toMatchObject({ kind: 'operation', sign: '+', accountId: 7 })
      // both sides resolved to different own accounts: transfer
      expect(vm.rows[2]).toMatchObject({ kind: 'transfer', fromAccountId: 7, toAccountId: 9, accountId: 7 })
      expect(vm.skippedRows[0]).toMatchObject({ note: 'Saldo', selected: false })
    })

    it('falls back to the source account when no side is resolved', async () => {
      const { vm } = await extractWith([
        { date: '2024-01-15', note: 'Esselunga', amount: '42.50', from_account: null, to_account: null, kind: 'operation', type_name: 'Spesa alimentare' },
        { date: '2024-01-16', note: 'Verso banca esterna', amount: '10.00', from_account: 'Conto UniCredit', to_account: 'Banca esterna', kind: 'transfer', type_name: null },
      ])
      expect(vm.rows[0]).toMatchObject({ kind: 'operation', sign: '-', accountId: 7 })
      // a transfer whose other side is not an own account becomes an operation
      expect(vm.rows[1]).toMatchObject({ kind: 'operation', sign: '-', accountId: 7, fromAccountId: null, toAccountId: null })
    })
  })

  describe('extractWithAI error paths', () => {
    afterEach(() => {
      vi.unstubAllGlobals()
    })

    async function pickFile(wrapper: Awaited<ReturnType<typeof mountView>>) {
      const file = new File(['x'], 'statement.png', { type: 'image/png' })
      const input = wrapper.find('input[type=file]')
      Object.defineProperty(input.element, 'files', { value: [file], configurable: true })
      await input.trigger('change')
      await flushPromises()
    }

    it('shows the server error when the extraction endpoint answers an error', async () => {
      const wrapper = await mountView()
      vi.stubGlobal('fetch', vi.fn().mockResolvedValue({ ok: false, json: () => Promise.resolve({ error: 'Errore AI' }) }))
      await pickFile(wrapper)
      expect(wrapper.text()).toContain('Errore AI')
      wrapper.unmount()
    })

    it('shows a network error when the extraction request rejects', async () => {
      const wrapper = await mountView()
      vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('rete giù')))
      await pickFile(wrapper)
      expect(wrapper.text()).toContain('Errore di rete')
      wrapper.unmount()
    })
  })
})
