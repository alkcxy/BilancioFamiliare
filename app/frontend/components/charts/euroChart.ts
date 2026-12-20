import type { TooltipItem } from 'chart.js'
import { axisEuro, currency } from '../../utils/format'

// Y axis in euro with compact labels (k€/M€) and an explicit unit title
export function euroYAxis() {
  return {
    title: { display: true, text: 'Euro (€)' },
    ticks: { callback: (value: number | string) => axisEuro(Number(value)) },
  }
}

export function barEuroTooltip(ctx: TooltipItem<'bar' | 'line'>): string {
  return `${ctx.dataset.label ?? ''}: ${currency(ctx.parsed.y)}`
}

export function doughnutEuroTooltip(ctx: TooltipItem<'doughnut'>): string {
  return `${ctx.label ?? ''}: ${currency(ctx.parsed)}`
}
