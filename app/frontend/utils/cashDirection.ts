import type { Direction, Operation } from '../types'

// Sign of a direction for statistics, mirroring Movement.signed_value:
// money leaving the spendable perimeter is positive, money entering it
// negative, internal flows zero.
export function signedValueOf(direction: Direction, amount: number): number {
  if (direction === 'cost' || direction === 'invested') return amount
  if (direction === 'income' || direction === 'disinvested') return -amount
  return 0
}

// Direction of an operation row, with a sign-based fallback for rows
// serialized before the backend field existed (stale cache fragments).
export function directionOfOperation(op: Operation): Direction {
  return op.direction ?? (op.sign === '-' ? 'cost' : 'income')
}

// Net signed amount of a transfer row: the backend field when present,
// derived from the direction otherwise (stale cache fragments).
export function signedAmountOfTransfer(t: {
  direction: Direction
  amount: number
  signed_amount?: number
}): number {
  return typeof t.signed_amount === 'number' ? t.signed_amount : signedValueOf(t.direction, Number(t.amount))
}
