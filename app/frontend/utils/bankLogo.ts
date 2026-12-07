// Keyword in the account name -> local SVG in public/logos.
// Longer keywords are matched first so specific names win (e.g. bancoposta over banco).
const LOGO_BY_KEYWORD: Record<string, string> = {
  'trade republic': '/logos/trade-republic.svg',
  traderepublic: '/logos/trade-republic.svg',
  bancoposta: '/logos/poste-italiane.svg',
  sanpaolo: '/logos/intesa-sanpaolo.svg',
  unicredit: '/logos/unicredit.svg',
  satispay: '/logos/satispay.svg',
  paypal: '/logos/paypal.svg',
  revolut: '/logos/revolut.svg',
  fineco: '/logos/fineco.svg',
  widiba: '/logos/widiba.png',
  amazon: '/logos/amazon.svg',
  poste: '/logos/poste-italiane.svg',
  intesa: '/logos/intesa-sanpaolo.svg',
  isybank: '/logos/isybank.svg',
  banco: '/logos/banco-bpm.svg',
  bper: '/logos/bper.svg',
  bpm: '/logos/banco-bpm.svg',
  n26: '/logos/n26.svg',
}

const SORTED_LOGO_ENTRIES = Object.entries(LOGO_BY_KEYWORD).sort((a, b) => b[0].length - a[0].length)

// Logo path for a known bank/card name, null when unrecognized (caller shows a generic icon).
export function bankLogoPath(name: string | null | undefined): string | null {
  if (!name) return null
  const normalized = name.toLowerCase()
  for (const [keyword, path] of SORTED_LOGO_ENTRIES) {
    if (normalized.includes(keyword)) return path
  }
  return null
}

// Generic icon for an account: cash icon for the Contanti wallet, bank icon otherwise.
export function accountIcon(cash: boolean | null | undefined): string {
  return cash ? 'bi-cash' : 'bi-bank'
}

export interface CashBadge {
  label: string
  class: string
}

// Badge shown only on cash accounts, null otherwise.
export function cashBadge(cash: boolean | null | undefined): CashBadge | null {
  return cash ? { label: '💵 Contanti', class: 'bg-info' } : null
}
