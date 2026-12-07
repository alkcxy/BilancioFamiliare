<script setup lang="ts">
defineProps<{
  page: number
  totalPages: number
  total: number
}>()

const emit = defineEmits<{
  (e: 'goTo', page: number): void
}>()
</script>

<template>
  <div class="pagination-bar d-flex justify-content-between align-items-center mb-2">
    <div class="text-muted small">Pagina {{ page }} di {{ totalPages }} — {{ total }} risultati</div>
    <div>
      <button data-testid="page-prev" class="btn btn-sm btn-outline-secondary me-1" :disabled="page <= 1" @click="emit('goTo', page - 1)">« Indietro</button>
      <button data-testid="page-next" class="btn btn-sm btn-outline-secondary" :disabled="page >= totalPages" @click="emit('goTo', page + 1)">Avanti »</button>
    </div>
  </div>
</template>
