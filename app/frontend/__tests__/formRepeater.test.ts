import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import FormRepeater from '../views/operations/FormRepeater.vue'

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
    const badges = wrapper.findAll('.badge').map((b) => b.text())
    expect(badges).toContain('15/2/2026')
    expect(badges).toContain('15/4/2026')
    expect(badges).toContain('15/5/2026')
    expect(badges).not.toContain('15/3/2026')
    expect(wrapper.text()).toContain('1 data esclusa:')
  })

  it('shows all dates and no exclusion note when nothing is suppressed', () => {
    const wrapper = mount(FormRepeater, { props: { ...baseProps } })
    const badges = wrapper.findAll('.badge').map((b) => b.text())
    expect(badges).toEqual(['15/2/2026', '15/3/2026', '15/4/2026', '15/5/2026'])
    expect(wrapper.text()).not.toContain('esclusa')
  })

  it('lists suppressed dates as struck-through badges with a restore button that emits unsuppress', async () => {
    const wrapper = mount(FormRepeater, {
      props: { ...baseProps, suppressed: ['2026-03-15'] },
    })
    const restoreBtn = wrapper.find('button[title="Ripristina questa data"]')
    expect(restoreBtn.exists()).toBe(true)
    expect(wrapper.text()).toContain('15/3/2026')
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
    const badges = wrapper.findAll('.badge.text-bg-secondary').map((b) => b.text())
    expect(badges).not.toContain('15/2/2026')
    expect(badges).toContain('15/3/2026')
  })

  it('caps long previews with a "+N altre" note', () => {
    const wrapper = mount(FormRepeater, {
      props: { ...baseProps, lastDateRepeat: '2027-06-15' },
    })
    const badges = wrapper.findAll('.badge')
    expect(badges.length).toBe(12)
    expect(wrapper.text()).toContain('+ 5 altre')
  })
})
