<script setup lang="ts">
import { Doughnut } from 'vue-chartjs'
import { Chart as ChartJS, ArcElement, Tooltip, Legend } from 'chart.js'
import { doughnutEuroTooltip } from './euroChart'

ChartJS.register(ArcElement, Tooltip, Legend)

const options = {
  responsive: true,
  plugins: { legend: { position: 'right' as const }, tooltip: { callbacks: { label: doughnutEuroTooltip } } },
}

defineProps<{
  data: { labels: string[]; datasets: { label: string; data: number[]; backgroundColor?: string | string[] }[] }
}>()
</script>

<template>
  <Doughnut :data="data" :options="options" />
</template>
