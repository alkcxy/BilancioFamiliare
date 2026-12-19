<script setup lang="ts">
import { computed } from 'vue'
import { Bar } from 'vue-chartjs'
import { Chart as ChartJS, CategoryScale, LinearScale, BarElement, Title, Tooltip, Legend } from 'chart.js'

ChartJS.register(CategoryScale, LinearScale, BarElement, Title, Tooltip, Legend)

const props = defineProps<{
  data: { labels: string[]; datasets: { label: string; data: number[]; backgroundColor?: string | string[]; background_color?: string | string[] }[] }
}>()

// API payloads use snake_case keys; Chart.js reads camelCase
const chartData = computed(() => ({
  labels: props.data.labels,
  datasets: props.data.datasets.map((ds) => ({ ...ds, backgroundColor: ds.backgroundColor ?? ds.background_color })),
}))
</script>

<template>
  <Bar :data="chartData" :options="{ responsive: true, plugins: { legend: { display: true } } }" />
</template>
