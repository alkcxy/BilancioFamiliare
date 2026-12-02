import { describe, it, expect } from 'vitest'
import { frequentOperations, frequentOperationQuery } from '../utils/frequentOperations'
import { op } from './fixtures/operation'

function template(id: number, overrides: Partial<Parameters<typeof op>[0]> = {}) {
  return op({ id, ...overrides })
}

describe('frequentOperations', () => {
  it('groups operations by sign, type and user, counting occurrences', () => {
    const ops = [
      template(1, { sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', date: '2026-01-05' }),
      template(2, { sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', date: '2026-02-05' }),
      template(3, { sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', date: '2026-03-05' }),
      template(4, { sign: '-', type_id: 2, user_id: 1, amount: 5, note: '', date: '2026-03-06' }),
    ]

    const res = frequentOperations(ops)

    expect(res).toHaveLength(2)
    expect(res[0].count).toBe(3)
    expect(res[0].typeId).toBe(1)
    expect(res[0].amount).toBe(10)
    expect(res[0].note).toBe('Lidl')
    expect(res[0].lastDate).toBe('2026-03-05')
    expect(res[1].count).toBe(1)
  })

  it('raggruppa per tipo/segno/utente: importi diversi della stessa operazione restano un solo gruppo', () => {
    const ops = [
      template(1, { sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Autostrada', date: '2026-01-05' }),
      template(2, { sign: '-', type_id: 1, user_id: 1, amount: 25, note: 'Autostrada', date: '2026-02-10' }),
    ]

    const res = frequentOperations(ops, 10, '2026-06-15')

    expect(res).toHaveLength(1)
    expect(res[0].count).toBe(2)
    expect(res[0].amount).toBe(25) // amount of the most recent occurrence
    expect(res[0].note).toBe('Autostrada')
    expect(res[0].lastDate).toBe('2026-02-10')
  })

  it('in caso di date uguali vince l\'ultima occorrenza incontrata', () => {
    const ops = [
      template(1, { type_id: 1, amount: 10, note: 'prima', date: '2026-03-01' }),
      template(2, { type_id: 1, amount: 99, note: 'seconda', date: '2026-03-01' }),
    ]

    const res = frequentOperations(ops, 10, '2026-06-15')

    expect(res).toHaveLength(1)
    expect(res[0].amount).toBe(99)
    expect(res[0].note).toBe('seconda')
  })

  it('does not split groups by note: the shortcut shows the note of the most recent occurrence', () => {
    const ops = [
      template(1, { note: 'Mutuo', date: '2026-01-05' }),
      template(2, { note: '  Mutuo rata  ', date: '2026-02-05' }),
    ]

    const res = frequentOperations(ops, 10)

    expect(res).toHaveLength(1)
    expect(res[0].count).toBe(2)
    expect(res[0].note).toBe('Mutuo rata')
  })

  it('distinguishes templates by sign, user or type only (amount and note never split a group)', () => {
    const base = { sign: '-' as const, type_id: 1, user_id: 1, amount: 10, note: 'x' }
    const ops = [
      template(1, base),
      template(2, { ...base, sign: '+' }),
      template(3, { ...base, amount: 20 }),
      template(4, { ...base, user_id: 2 }),
      template(5, { ...base, type_id: 2 }),
      template(6, { ...base, note: 'y' }),
    ]

    const res = frequentOperations(ops, 10)

    expect(res).toHaveLength(4)
    expect(res.find((r) => r.key === '-|1|1')?.count).toBe(3)
  })

  it('sorts by count desc, then by most recent date desc', () => {
    const ops = [
      template(1, { type_id: 1, note: 'A', date: '2026-01-10' }),
      template(2, { type_id: 1, note: 'A', date: '2026-02-10' }),
      template(3, { type_id: 2, note: 'B', date: '2026-03-01' }),
      template(4, { type_id: 2, note: 'B', date: '2026-03-02' }),
      template(5, { type_id: 3, note: 'C', date: '2026-04-01' }),
    ]

    const res = frequentOperations(ops)

    expect(res.map((r) => r.note)).toEqual(['B', 'A', 'C'])
  })

  it('limits the result to the requested number of shortcuts', () => {
    const ops = Array.from({ length: 7 }, (_, i) =>
      template(i + 1, { type_id: i + 1, note: `t${i + 1}` }),
    )

    expect(frequentOperations(ops, 3)).toHaveLength(3)
    expect(frequentOperations(ops, 5)).toHaveLength(5)
    expect(frequentOperations(ops)).toHaveLength(5) // default limit
  })

  it('returns an empty array when there are no operations', () => {
    expect(frequentOperations([])).toEqual([])
  })
})

describe('future occurrences (already scheduled repeats)', () => {
  const TODAY = '2026-06-15'

  it('esclude solo i gruppi con TUTTE le occorrenze future; un gruppo misto passato+futuro resta visibile', () => {
    const ops = [
      template(1, { type_id: 1, note: 'misto', date: '2026-01-05' }),
      // same group as id 1, but scheduled in the future (e.g. repeater): the group still has a past occurrence
      template(2, { type_id: 1, note: 'misto', date: '2026-07-01' }),
      template(3, { type_id: 2, note: 'solo futuro', date: '2026-08-01' }),
      template(4, { type_id: 2, note: 'solo futuro', date: '2026-09-01' }),
      template(5, { type_id: 3, note: 'passato', date: '2026-02-10' }),
    ]

    const res = frequentOperations(ops, 10, TODAY)

    expect(res.map((r) => r.note).sort()).toEqual(['misto', 'passato'])
  })

  it('un\'occorrenza con data uguale a oggi non è futura e non esclude il template', () => {
    const ops = [
      template(1, { type_id: 1, note: 'A', date: '2026-06-15' }),
      template(2, { type_id: 1, note: 'A', date: '2026-01-05' }),
    ]

    const res = frequentOperations(ops, 10, TODAY)

    expect(res).toHaveLength(1)
    expect(res[0].note).toBe('A')
    expect(res[0].count).toBe(2)
  })

  it('usa la data LOCALE corrente come default per today (stessa formula locale)', () => {
    const d = new Date()
    const localToday = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
    const t = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)
    const localTomorrow = `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`
    const ops = [
      template(1, { type_id: 1, note: 'futuro', date: localTomorrow }),
      template(2, { type_id: 2, note: 'oggi', date: localToday }),
    ]

    const res = frequentOperations(ops, 10)

    expect(res.map((r) => r.note)).toEqual(['oggi'])
  })
})

describe('frequentOperationQuery', () => {
  it('builds a /operations/new location pre-filled with every form field', () => {
    const [first] = frequentOperations([
      template(1, { sign: '-', type_id: 7, user_id: 3, amount: 42.5, note: 'Bolletta' }),
    ])

    expect(frequentOperationQuery(first)).toEqual({
      path: '/operations/new',
      query: { type_id: 7, sign: '-', user_id: 3, amount: 42.5, note: 'Bolletta' },
    })
  })
})
