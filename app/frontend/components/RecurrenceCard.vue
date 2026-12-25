<script setup lang="ts">
import type { RecurrenceGroup } from '../types'
import { formatDate } from '../utils/format'

// The recurrence card of the movement detail pages, shared with the
// recurrences page so both render the identical template. currentId is the
// movement being viewed: the master link shows only on realized children.
defineProps<{ recurrence: RecurrenceGroup; basePath: string; currentId: number }>()
</script>

<template>
  <div class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Ricorrenza</h3>
    </div>
    <div class="card-body">
      <p v-if="recurrence.master_id !== currentId" class="mb-2">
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
        <strong>Prossime occorrenze previste:</strong> <span v-for="p in recurrence.planned" :key="p.date" class="badge text-bg-secondary me-1">{{ formatDate(p.date) }}</span>
      </div>
      <div v-if="recurrence.suppressed?.length" class="mt-2">
        <strong>Date rimosse:</strong> <span v-for="d in recurrence.suppressed" :key="d" class="badge text-bg-light text-decoration-line-through me-1">{{ formatDate(d) }}</span>
      </div>
    </div>
  </div>
</template>
