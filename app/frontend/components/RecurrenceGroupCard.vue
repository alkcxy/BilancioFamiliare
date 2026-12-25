<script setup lang="ts">
import type { RecurrenceGroup } from '../types'
import { formatDate } from '../utils/format'

// The recurrence card of the movement detail pages, shared with the
// recurrences page. The optional date-action slot renders next to each
// planned or removed date (the detail pages do not use it).
withDefaults(defineProps<{
  recurrence: RecurrenceGroup
  basePath: string
  showMasterLink?: boolean
}>(), { showMasterLink: true })
</script>

<template>
  <div class="card mb-3 recurrence-group-card">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Ricorrenza</h3>
    </div>
    <div class="card-body">
      <p v-if="showMasterLink" class="mb-2">
        <strong>Creato da:</strong> <router-link :to="`${basePath}/${recurrence.master_id}`" class="badge text-bg-success me-1 text-decoration-none">{{ formatDate(recurrence.master_date) }}</router-link>
      </p>
      <div v-if="recurrence.siblings.length">
        <strong>Occorrenze create:</strong> <router-link
          v-for="s in recurrence.siblings"
          :key="s.id"
          :to="`${basePath}/${s.id}`"
          class="badge text-bg-success me-1 text-decoration-none"
        >{{ formatDate(s.date) }}</router-link>
      </div>
      <div v-if="recurrence.planned.length" class="mt-2">
        <strong>Prossime occorrenze previste:</strong> <template v-for="p in recurrence.planned" :key="p.date"><span class="badge text-bg-secondary me-1">{{ formatDate(p.date) }}</span><slot name="date-action" :date="p.date" :suppressed="false" /></template>
      </div>
      <div v-if="recurrence.suppressed?.length" class="mt-2">
        <strong>Date rimosse:</strong> <template v-for="d in recurrence.suppressed" :key="d"><span class="badge text-bg-light text-decoration-line-through me-1">{{ formatDate(d) }}</span><slot name="date-action" :date="d" :suppressed="true" /></template>
      </div>
    </div>
  </div>
</template>
