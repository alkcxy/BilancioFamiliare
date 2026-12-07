import { describe, it, expect, vi, beforeEach } from 'vitest'

const mocks = vi.hoisted(() => ({
  patch: vi.fn(),
  post: vi.fn(),
}))

vi.mock('../lib/api', () => ({
  api: { patch: mocks.patch, post: mocks.post },
}))

import { withdrawalService } from '../services/withdrawalService'

describe('withdrawalService.archive', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.patch.mockResolvedValue({})
  })

  it('sends archive and complete flags so the withdrawal lands in the archive view', async () => {
    await withdrawalService.archive(7)
    expect(mocks.patch).toHaveBeenCalledWith('/withdrawals/7.json', {
      withdrawal: { archive: true, complete: true },
    })
  })
})

describe('withdrawalService account_id payload', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.post.mockResolvedValue({})
    mocks.patch.mockResolvedValue({})
  })

  it('post forwards account_id when an account is selected', async () => {
    await withdrawalService.post({ date: '2026-01-10', user_id: 1, amount: 100, note: 'x', account_id: 7 })
    expect(mocks.post).toHaveBeenCalledWith('/withdrawals.json', {
      withdrawal: { date: '2026-01-10', user_id: 1, amount: 100, note: 'x', account_id: 7 },
    })
  })

  it('post omits account_id when no account is selected', async () => {
    await withdrawalService.post({ date: '2026-01-10', user_id: 1, amount: 100 })
    expect(mocks.post).toHaveBeenCalledWith('/withdrawals.json', {
      withdrawal: { date: '2026-01-10', user_id: 1, amount: 100 },
    })
  })

  it('put forwards account_id: null to clear the account', async () => {
    await withdrawalService.put(3, { date: '2026-01-10', user_id: 1, amount: 100, account_id: null })
    expect(mocks.patch).toHaveBeenCalledWith('/withdrawals/3.json', {
      withdrawal: { date: '2026-01-10', user_id: 1, amount: 100, account_id: null },
    })
  })
})
