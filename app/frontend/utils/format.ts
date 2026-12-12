export function currency(value: number | string | null | undefined): string {
  if (value == null || value === '') return ''
  const n = typeof value === 'number' ? value : Number(value)
  if (Number.isNaN(n)) return String(value)
  return n.toLocaleString('it-IT', { style: 'currency', currency: 'EUR' })
}

export function formatDate(iso: string): string {
  const m = /^(\d{4})-(\d{2})-\d{2}/.exec(iso)
  if (!m) return iso
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(iso.slice(8, 10))).toLocaleDateString('it-IT')
}

export function formatYearMonth(ym: string): string {
  const m = /^(\d{4})-(\d{2})$/.exec(ym)
  if (!m) return ym
  return new Date(Number(m[1]), Number(m[2]) - 1, 1).toLocaleDateString('it-IT', { month: 'short', year: 'numeric' })
}
