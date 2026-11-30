import { describe, it, expect, vi } from 'vitest'
import { mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../stores/operations'
import MonthSpendingTop from '../components/MonthSpendingTop.vue'
import { operationService } from '../services/operationService'

vi.mock('../services/operationService', () => ({
  operationService: { year: vi.fn(), getMax: vi.fn() },
}))
import { monthSpendingTop, yearOpsForType, yearSpendingTop, yearTopBySpendNoRoof } from '../utils/monthSpendingTop'
import { op } from './fixtures/operation'

const REF = '2026-11-27'

function type(id: number, name: string, extra: Record<string, unknown> = {}) {
  return { id, name, ...extra }
}

function monthOp(id: number, amount: number, t: ReturnType<typeof type>, month = 11) {
  return op({ id, amount, type: t, type_id: t.id, year: 2026, month, day: 1, date: `2026-${String(month).padStart(2, '0')}-01` })
}

describe('monthSpendingTop', () => {
  it('groups current-month expenses by category and ignores income', () => {
    const mOps = [
      monthOp(1, 30, type(1, 'Alimentari')),
      monthOp(2, 20, type(1, 'Alimentari')),
      monthOp(3, 999, type(1, 'Alimentari'), 11),
    ]
    const res = monthSpendingTop([mOps[0], mOps[1], { ...mOps[2], sign: '+' }], [], REF)
    expect(res.topAbsolute).toHaveLength(1)
    expect(res.topAbsolute[0]).toMatchObject({ typeName: 'Alimentari', total: 50 })
  })

  it('limits the absolute list to 5 entries ordered by current-month total', () => {
    const mOps = Array.from({ length: 8 }, (_, i) => monthOp(i + 1, (i + 1) * 100, type(i + 1, `Cat${i + 1}`)))
    const res = monthSpendingTop(mOps, [], REF, 5)
    expect(res.topAbsolute.map((e) => e.typeName)).toEqual(['Cat8', 'Cat7', 'Cat6', 'Cat5', 'Cat4'])
  })

  it('computes month overage (current-month total vs roof)', () => {
    const roof = type(1, 'Sport', { spending_roof: 100 })
    const mOps = [monthOp(1, 150, roof), monthOp(2, 90, type(2, 'Casa', { spending_roof: 100 }))]
    const res = monthSpendingTop(mOps, [], REF, 1000)
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Sport', 'Casa'])
    const sport = res.topOverAmount[0]
    expect(sport.overAmount).toBeCloseTo(50)
    expect(sport.overPct).toBeCloseTo(50)
    expect(sport.total).toBe(150)
    expect(res.topOverAmount[1].overAmount).toBeNull() // Casa: under roof, filler
    expect(res.topAbsolute[0].total).toBe(150)
  })

  it('sorts month overage lists desc by overage', () => {
    const a = type(1, 'Auto', { spending_roof: 100 })
    const b = type(2, 'Casa', { spending_roof: 100 })
    const mOps = [monthOp(1, 130, a, 11), monthOp(2, 300, b, 11)]
    const res = monthSpendingTop(mOps, [], REF, 1000)
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Casa', 'Auto'])
    expect(res.topOverPct.map((e) => e.typeName)).toEqual(['Casa', 'Auto'])
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(200)
    expect(res.topOverAmount[1].overAmount).toBeCloseTo(30)
  })

  it('prefers the spending_limit entry over spending_roof for the current month', () => {
    const t = type(1, 'Sport', {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 11, amount: 100 } },
    })
    const res = monthSpendingTop([monthOp(99, 150, t, 11)], [], REF, 1000)
    expect(res.topOverAmount[0].roof).toBe(100)
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(50)
  })

  it('fills the overage top-5 with the closest under-roof categories when fewer over', () => {
    const over1 = type(1, 'Sport', { spending_roof: 100 })
    const near1 = type(2, 'Casa', { spending_roof: 100 }) // 90 -> manca 10
    const near2 = type(3, 'Auto', { spending_roof: 200 }) // 150 -> manca 50
    const far = type(4, 'Extra', { spending_roof: 1000 }) // 100 -> manca 900
    const noRoof = type(5, 'Altro')
    const mOps = [
      monthOp(1, 150, over1, 11),
      monthOp(2, 90, near1, 11),
      monthOp(3, 150, near2, 11),
      monthOp(4, 100, far, 11),
      monthOp(5, 500, noRoof, 11),
    ]
    const res = monthSpendingTop(mOps, [], REF, 5)
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Sport', 'Casa', 'Auto', 'Extra'])
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(50)
    expect(res.topOverAmount[1].overAmount).toBeNull() // filler, closest to roof
    expect(res.topOverPct.map((e) => e.typeName)).toEqual(['Sport', 'Casa', 'Auto', 'Extra'])
  })

  it('yearSpendingTop returns three top-5 lists on yearly totals (over vs roof*12)', () => {
    const t = type(1, 'Sport', { spending_roof: 100 }) // yearly roof 1200
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 150, t, (i % 12) + 1)), // 1800 -> +600, +50%
      ...Array.from({ length: 12 }, (_, i) => monthOp(50 + i, 80, type(2, 'Casa', { spending_roof: 100 }), (i % 12) + 1)), // 960 < 1200
    ]
    const res = yearSpendingTop(yOps, 2026, REF)
    expect(res.topAbsolute[0]).toMatchObject({ typeName: 'Sport', total: 1800 })
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Sport', 'Casa'])
    expect(res.topOverAmount[0]).toMatchObject({ typeName: 'Sport', roof: 100 })
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(600)
    expect(res.topOverAmount[1].overAmount).toBeNull() // Casa under yearly roof, filler
    expect(res.topOverPct[0].overPct).toBeCloseTo(50)
  })

  it('yearSpendingTop prefers the spending_limit entry for the yearly roof', () => {
    const t = type(1, 'Sport', {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 1, amount: 100 } }, // yearly 1200
    })
    const yOps = Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 150, t, (i % 12) + 1)) // 1800
    const res = yearSpendingTop(yOps, 2026, REF)
    expect(res.topOverAmount[0].roof).toBe(100)
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(600)
  })

  it('groups by type id, so two categories with the same name stay separate', () => {
    const a = type(1, 'Dup', { spending_roof: 100 })
    const b = type(2, 'Dup', { spending_roof: 1000 })
    const mOps = [monthOp(1, 150, a, 11), monthOp(2, 150, b, 11)]
    const res = monthSpendingTop(mOps, [], REF, 1000)
    expect(res.topAbsolute).toHaveLength(2)
    expect(res.topAbsolute.map((e) => e.typeId).sort()).toEqual([1, 2])
    const over = res.topOverAmount.find((e) => e.typeId === 1)!
    expect(over.overAmount).toBeCloseTo(50)
    expect(res.topOverAmount.find((e) => e.typeId === 2)!.overAmount).toBeNull()
  })

  it('treats roof 0 as a real limit: spending is over, overPct stays null (no Infinity%)', () => {
    const t = type(1, 'Casa', { spending_roof: 0 })
    const res = monthSpendingTop([monthOp(1, 50, t, 11)], [], REF, 1000)
    const e = res.topOverAmount.find((x) => x.typeName === 'Casa')
    expect(e).toBeTruthy()
    expect(e!.overAmount).toBeCloseTo(50)
    expect(e!.overPct).toBeNull()
    expect(res.topAbsolute[0].roof).toBe(0)
  })

  it('returns empty lists when the month has no expenses', () => {
    const yOps = [monthOp(1, 100, type(1, 'Casa', { spending_roof: 50 }), 10)]
    const res = monthSpendingTop([], yOps, REF, 5)
    expect(res.topAbsolute).toHaveLength(0)
    expect(res.topOverAmount).toHaveLength(0)
    expect(res.topOverPct).toHaveLength(0)
  })

  it('does not use year-only categories as month overage fillers', () => {
    const roofed = type(1, 'Casa', { spending_roof: 100 })
    const yOps = [monthOp(1, 500, roofed, 10)] // last month only
    const res = monthSpendingTop([monthOp(2, 30, type(2, 'Bar'), 11)], yOps, REF, 5)
    expect(res.topOverAmount).toHaveLength(0)
    expect(res.topOverPct).toHaveLength(0)
    expect(res.topAbsolute.map((e) => e.typeName)).toEqual(['Bar'])
  })

  it('computes the yearly roof as the sum of the 12 monthly roofs (mid-year limit change)', () => {
    const t = type(1, 'Sport', {
      spending_limit: {
        '1': { year: 2026, month: 1, amount: 100 },
        '2': { year: 2026, month: 7, amount: 200 },
      },
    })
    // 6*100 + 6*200 = 1800 yearly roof
    const yOps = Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 150, t, (i % 12) + 1)) // 1800
    const res = yearSpendingTop(yOps, 2026, REF)
    expect(res.topOverAmount[0].base).toBeCloseTo(1800)
    expect(res.topOverAmount[0].overAmount).toBeNull() // exactly at roof, not over
    const yOps2 = Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 160, t, (i % 12) + 1)) // 1920
    const res2 = yearSpendingTop(yOps2, 2026, REF)
    expect(res2.topOverAmount[0].overAmount).toBeCloseTo(120)
    expect(res2.topOverPct[0].overPct).toBeCloseTo((120 / 1800) * 100)
  })

  it('applies the limit to the overage lists too', () => {
    const mOps = Array.from({ length: 8 }, (_, i) => monthOp(i + 1, (i + 1) * 100, type(i + 1, `Cat${i + 1}`, { spending_roof: 10 })))
    const res = monthSpendingTop(mOps, [], REF, 3)
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Cat8', 'Cat7', 'Cat6'])
    expect(res.topOverPct.map((e) => e.typeName)).toEqual(['Cat8', 'Cat7', 'Cat6'])
  })

  it('yearTopBySpendNoRoof returns only categories without an effective roof, top by spend', () => {
    const withRoof = type(1, 'Casa', { spending_roof: 100 })
    const withLimit = type(2, 'Sport', { spending_limit: { '1': { year: 2026, month: 1, amount: 50 } } })
    const noRoof1 = type(3, 'Bar')
    const noRoof2 = type(4, 'Extra')
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 100, withRoof, (i % 12) + 1)), // 1200, roofed
      ...Array.from({ length: 12 }, (_, i) => monthOp(20 + i, 50, withLimit, (i % 12) + 1)), // 600, limited
      monthOp(40, 30, noRoof1, 11),
      monthOp(41, 70, noRoof2, 11),
    ]
    const res = yearTopBySpendNoRoof(yOps, 2026, REF, 5)
    expect(res.map((e) => e.typeName)).toEqual(['Extra', 'Bar'])
    expect(res.every((e) => e.roof === null)).toBe(true)
  })

  it('yearOpsForType returns the category ops of the year, newest first', () => {
    const t = type(7, 'Sport')
    const ops = [
      monthOp(1, 10, t, 3),
      monthOp(2, 20, t, 11),
      monthOp(3, 30, t, 11),
      monthOp(4, 40, type(8, 'Altro'), 11),
    ]
    const res = yearOpsForType(ops, 7)
    expect(res.map((o) => o.id)).toEqual([3, 2, 1])
  })

  it('excludes under-roof and roofless categories from overage lists', () => {
    const withRoof = type(1, 'Casa', { spending_roof: 1000 })
    const noRoof = type(2, 'Extra')
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 50, withRoof, (i % 12) + 1)), // avg 50 < 1000
      ...Array.from({ length: 12 }, (_, i) => monthOp(50 + i, 10, noRoof, (i % 12) + 1)),
    ]
    const res = monthSpendingTop(yOps, yOps, REF)
    // no category is over, but the roofed one appears as filler with overAmount null
    expect(res.topOverAmount.map((e) => [e.typeName, e.overAmount])).toEqual([['Casa', null]])
    expect(res.topOverPct.map((e) => [e.typeName, e.overPct])).toEqual([['Casa', null]])
    expect(res.topAbsolute.find((e) => e.typeName === 'Extra')!.roof).toBeNull()
  })
})

describe('zero roof', () => {
  it('treats a roof of 0 as a real limit: any spending is over', () => {
    const t = type(1, 'Zero', { spending_roof: 0 })
    const res = monthSpendingTop([monthOp(1, 25, t)], [], REF)
    const e = res.topOverAmount.find((x) => x.typeName === 'Zero')
    expect(e).toBeTruthy()
    expect(e!.overAmount).toBeCloseTo(25)
    expect(e!.overPct).toBeNull()
    expect(e!.base).toBe(0)
  })
})

describe('MonthSpendingTop operations modal', () => {
  it('shows the sign and color of each operation in the modal list', async () => {
    setActivePinia(createPinia())
    const store = useOperationsStore()
    const y = new Date().getFullYear()
    const m = new Date().getMonth() + 1
    const mk = (id: number, sign: '+' | '-', amount: number) =>
      op({
        id,
        sign,
        amount,
        type_id: 1,
        year: y,
        month: m,
        day: 1,
        date: `${y}-${String(m).padStart(2, '0')}-01`,
        type: { id: 1, name: 'Assicurazione' },
      })
    const ops = [mk(1, '-', 330), mk(2, '+', 200)]
    store.setYear(y, ops)
    vi.mocked(operationService.year).mockResolvedValue(ops as never)

    const wrapper = mount(MonthSpendingTop, { global: { stubs: { RouterLink: true } } })
    await new Promise((r) => setTimeout(r, 0))
    await wrapper.vm.$nextTick()

    await wrapper.find('button.btn-link').trigger('click')
    const dialog = wrapper.find('[role="dialog"]')
    expect(dialog.exists()).toBe(true)
    const amounts = dialog.findAll('.list-group-item > span:last-child')
    const texts = amounts.map((a) => ({ text: a.text(), cls: a.classes() }))
    expect(texts.some((t) => t.text.includes('−') && t.cls.includes('text-danger'))).toBe(true)
    expect(texts.some((t) => t.text.includes('+') && t.cls.includes('text-success'))).toBe(true)
  })
})

describe('roofFrom', () => {
  it('reports when a zero roof starts instead of Infinity%', () => {
    const t = type(1, 'Mutuo', {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 11, amount: 0 } },
    })
    const res = monthSpendingTop([monthOp(1, 25, t, 11)], [], REF)
    const e = res.topOverAmount.find((x) => x.typeName === 'Mutuo')
    expect(e!.base).toBe(0)
    expect(e!.overPct).toBeNull()
    expect(e!.roofFrom).toBe('2026-11')
  })

  it('roofFrom is null when the plain spending_roof applies', () => {
    const t = type(1, 'Casa', { spending_roof: 100 })
    const res = monthSpendingTop([monthOp(1, 150, t, 11)], [], REF)
    expect(res.topOverAmount[0].roofFrom).toBeNull()
  })
})

describe('inactive categories in no-roof list', () => {
  it('yearTopBySpendNoRoof excludes inactive types', () => {
    const activeNoRoof = type(1, 'AttivaNoRoof')
    const inactiveNoRoof = { ...type(2, 'SpentaNoRoof'), disabled: true }
    const yOps = [monthOp(1, 100, activeNoRoof, 11), monthOp(2, 500, inactiveNoRoof as never, 11)]
    const res = yearTopBySpendNoRoof(yOps as never, 2026, REF, 5)
    expect(res.map((e) => e.typeName)).toEqual(['AttivaNoRoof'])
  })
})
