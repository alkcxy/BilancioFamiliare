<script setup lang="ts">
import { Line } from 'vue-chartjs'
import { Chart as ChartJS, CategoryScale, LinearScale, PointElement, LineElement, Title, Tooltip, Legend } from 'chart.js'
import { euroYAxis, barEuroTooltip } from './euroChart'

ChartJS.register(CategoryScale, LinearScale, PointElement, LineElement, Title, Tooltip, Legend)

const options = {
  responsive: true,
  scales: { y: euroYAxis() },
  plugins: { legend: { display: true }, tooltip: { callbacks: { label: barEuroTooltip } } },
}

defineProps<{
  data: { labels: string[]; datasets: { label: string; data: number[]; borderColor?: string; backgroundColor?: string }[] }
}>()
</script>

<template>
  <Line :data="data" :options="options" />
</template>
