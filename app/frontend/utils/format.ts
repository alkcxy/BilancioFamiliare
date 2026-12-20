import type { AccountKind } from '../types'
export function currency(value: number | string | null | undefined): string {
  if (value == null || value === '') return ''
  const n = typeof value === 'number' ? value : Number(value)
  if (Number.isNaN(n)) return String(value)
  return n.toLocaleString('it-IT', { style: 'currency', currency: 'EUR' })
}

// Euro label for chart axes, always in plain euros: 500 -> "500 €", 1500 -> "1.500 €"
export function axisEuro(value: number): string {
  return `${value.toLocaleString('it-IT', { maximumFractionDigits: 0 })} €`
}

export function parseItAmount(text: string): number | null {
  const t = text.trim().replace(/[€\s]/g, '')
  if (t === '') return null
  let normalized: string
  if (t.includes(',')) {
    normalized = t.replace(/\./g, '').replace(',', '.')
  } else if (/^\d+\.\d{3}$/.test(t)) {
    normalized = t.replace('.', '')
  } else {
    normalized = t
  }
  const n = Number(normalized)
  return Number.isFinite(n) ? n : null
}

export function formatItAmount(value: number | null | undefined): string {
  if (value == null || Number.isNaN(value)) return ''
  return value.toLocaleString('it-IT', { minimumFractionDigits: 2, maximumFractionDigits: 2 })
}

export function round2(n: number): number {
  return Math.round(n * 100) / 100
}

export function formatDate(iso: string): string {
  const m = /^(\d{4})-(\d{2})-\d{2}/.exec(iso)
  if (!m) return iso
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(iso.slice(8, 10))).toLocaleDateString('it-IT')
}

// Date -> ISO yyyy-mm-dd (local time, zero-padded)
export function isoOf(dt: Date): string {
  return `${dt.getFullYear()}-${String(dt.getMonth() + 1).padStart(2, '0')}-${String(dt.getDate()).padStart(2, '0')}`
}

// True when the activity date is missing or older than `days` days
export function activityStale(iso: string | null | undefined, days = 30): boolean {
  if (!iso) return true
  const d = new Date(`${iso.slice(0, 10)}T00:00:00`)
  if (Number.isNaN(d.getTime())) return true
  return (Date.now() - d.getTime()) / 86_400_000 > days
}

export function formatYearMonth(ym: string): string {
  const m = /^(\d{4})-(\d{2})$/.exec(ym)
  if (!m) return ym
  return new Date(Number(m[1]), Number(m[2]) - 1, 1).toLocaleDateString('it-IT', { month: 'short', year: 'numeric' })
}

export function kindLabel(kind: AccountKind): string {
  if (kind === 'cash') return '💵 Contanti'
  if (kind === 'investment') return '📈 Investimento'
  return '🏦 Banca'
}
