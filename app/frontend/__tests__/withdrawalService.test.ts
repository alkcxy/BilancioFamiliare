import { describe, it, expect, vi, beforeEach } from 'vitest'

const mocks = vi.hoisted(() => ({
  patch: vi.fn(),
}))

vi.mock('../lib/api', () => ({
  api: { patch: mocks.patch },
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
