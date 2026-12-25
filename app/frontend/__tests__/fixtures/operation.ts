import type { Operation } from '../../types'

export function op(overrides: Partial<Operation>): Operation {
  const o: Operation = {
    id: 1,
    note: '',
    sign: '-',
    amount: 10,
    signed_amount: 10,
    direction: 'cost',
    type_id: 1,
    user_id: 1,
    account_id: null,
    date: '2026-03-01',
    year: 2026,
    month: 3,
    day: 1,
    type: { id: 1, name: 'Alimentari' },
    user: { id: 1, name: 'Tester' },
    created_at: 0,
    updated_at: 0,
    url: '',
    ...overrides,
  }
  // fixture rows are orphans or one-sided: the backend signed amount and
  // direction follow the sign, unless the override pins them explicitly
  if (overrides.signed_amount === undefined) {
    o.signed_amount = o.sign === '-' ? Number(o.amount) : -Number(o.amount)
  }
  if (overrides.direction === undefined) {
    o.direction = o.sign === '-' ? 'cost' : 'income'
  }
  return o
}
