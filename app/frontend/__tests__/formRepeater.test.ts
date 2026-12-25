import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import FormRepeater from '../components/FormRepeater.vue'

// badge text includes the exclude-button glyph
const badgeDates = (wrapper: ReturnType<typeof mount>) =>
  wrapper.findAll('.badge').map((b) => b.text().replace(' ✕', ''))

const baseProps = {
  date: '2026-01-15',
  repeat: 1,
  intervalRepeat: 1,
  typeRepeat: '3',
  weekRepeat: '',
  wdayRepeat: '',
  lastDateRepeat: '2026-05-15',
  dayOfMonthRepeat: '15',
}

describe('FormRepeater date preview', () => {
  it('shows the occurrence dates as badges, capped, excluding suppressed dates', () => {
    const wrapper = mount(FormRepeater, {
      props: { ...baseProps, suppressed: ['2026-03-15'] },
    })
    const badges = badgeDates(wrapper)
    expect(badges).toContain('15/02/2026')
    expect(badges).toContain('15/04/2026')
    expect(badges).toContain('15/05/2026')
    expect(badges).not.toContain('15/03/2026')
    expect(wrapper.text()).toContain('1 data esclusa:')
  })

  it('shows all dates and no exclusion note when nothing is suppressed', () => {
    const wrapper = mount(FormRepeater, { props: { ...baseProps } })
    expect(badgeDates(wrapper)).toEqual(['15/02/2026', '15/03/2026', '15/04/2026', '15/05/2026'])
    expect(wrapper.text()).not.toContain('esclusa')
  })

  it('lists suppressed dates as struck-through badges with a restore button that emits unsuppress', async () => {
    const wrapper = mount(FormRepeater, {
      props: { ...baseProps, suppressed: ['2026-03-15'] },
    })
    const restoreBtn = wrapper.find('button[title="Ripristina questa data"]')
    expect(restoreBtn.exists()).toBe(true)
    expect(wrapper.text()).toContain('15/03/2026')
    await restoreBtn.trigger('click')
    expect(wrapper.emitted('unsuppress')).toEqual([['2026-03-15']])
  })

  it('shows realized occurrences as links and excludes them from the projection badges', () => {
    const wrapper = mount(FormRepeater, {
      props: { ...baseProps, realized: [{ id: 42, date: '2026-02-15' }] },
      global: { stubs: { RouterLink: true } },
    })
    expect(wrapper.text()).toContain('Operazioni già create:')
    const links = wrapper.findAll('router-link-stub').map((w) => w.attributes('to'))
    expect(links).toContain('/operations/42')
    const badges = wrapper.findAll('.badge.text-bg-secondary').map((b) => b.text().replace(' ✕', ''))
    expect(badges).not.toContain('15/02/2026')
    expect(badges).toContain('15/03/2026')
  })

  it('each preview badge has an exclude button emitting suppress with the iso date', async () => {
    const wrapper = mount(FormRepeater, { props: { ...baseProps } })
    const excludeBtn = wrapper.find('button[title="Escludi questa data"]')
    expect(excludeBtn.exists()).toBe(true)
    await excludeBtn.trigger('click')
    expect(wrapper.emitted('suppress')).toEqual([['2026-02-15']])
  })

  it('shows a 12-month preview when no end date is set', () => {
    const wrapper = mount(FormRepeater, { props: { ...baseProps, lastDateRepeat: '' } })
    const badges = badgeDates(wrapper)
    expect(badges).toHaveLength(12)
    expect(badges[0]).toBe('15/02/2026')
    expect(badges[11]).toBe('15/01/2027')
  })

  it('caps long previews with a "+N altre" note', () => {
    const wrapper = mount(FormRepeater, {
      props: { ...baseProps, lastDateRepeat: '2027-06-15' },
    })
    expect(wrapper.findAll('.badge.text-bg-secondary').length).toBe(12)
    expect(wrapper.text()).toContain('+ 5 altre')
  })
})

describe('FormRepeater monthly weekday mode', () => {
  const monthlyProps = { ...baseProps, dayOfMonthRepeat: '', weekRepeat: '', wdayRepeat: '' }

  it('allows selecting the week number before the weekday', () => {
    const wrapper = mount(FormRepeater, { props: monthlyProps })
    expect(wrapper.find('#rep-week-monthly').attributes('disabled')).toBeUndefined()
  })

  it('shows the preview once both week and weekday are set, in any order', async () => {
    const wrapper = mount(FormRepeater, { props: { ...monthlyProps, weekRepeat: '2' } })
    // week selected first, weekday still missing: no dates and no freeze
    expect(wrapper.findAll('.badge').length).toBe(0)
    await wrapper.setProps({ wdayRepeat: '1' })
    expect(wrapper.findAll('.badge').length).toBeGreaterThan(0)
  })

  it('keeps the week number when the weekday is cleared', async () => {
    const wrapper = mount(FormRepeater, { props: { ...monthlyProps, weekRepeat: '2', wdayRepeat: '1' } })
    await wrapper.find('#rep-wday-monthly').setValue('')
    expect(wrapper.emitted('update:weekRepeat')).toBeUndefined()
  })

  it('defaults the monthly day to the movement day when choosing Mesi', async () => {
    const wrapper = mount(FormRepeater, { props: { ...baseProps, typeRepeat: '', dayOfMonthRepeat: '' } })
    await wrapper.find('#rep-type').setValue('3')
    expect(wrapper.emitted('update:dayOfMonthRepeat')).toEqual([['15']])
  })

  it('uses the movement day in the day-of-month radio instead of 1', async () => {
    const wrapper = mount(FormRepeater, { props: { ...baseProps, dayOfMonthRepeat: '' } })
    await wrapper.find('#monthModeDay').setValue(true)
    expect(wrapper.emitted('update:dayOfMonthRepeat')).toEqual([['15']])
  })
})
