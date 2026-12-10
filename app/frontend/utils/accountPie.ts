const PALETTE = [
  '#0d6efd', '#198754', '#ffc107', '#dc3545', '#6f42c1',
  '#0dcaf0', '#fd7e14', '#20c997', '#6c757d', '#d63384',
]

// Doughnut chart data for account balances; zero-balance accounts are left out.
export function accountsPieData(rows: { name: string; balance: number }[]) {
  const nonZero = rows.filter((r) => r.balance !== 0)
  return {
    labels: nonZero.map((r) => r.name),
    datasets: [
      {
        label: 'Saldo',
        data: nonZero.map((r) => r.balance),
        backgroundColor: nonZero.map((_, i) => PALETTE[i % PALETTE.length]),
      },
    ],
  }
}
