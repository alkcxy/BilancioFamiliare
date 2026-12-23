<script setup lang="ts">
import { currency, formatDate } from '../utils/format'
import type { CalendarTransfer } from '../types'

defineProps<{ transfers: CalendarTransfer[] }>()

function rowKey(t: CalendarTransfer): string {
  return t.planned ? `planned-${t.master_id}-${t.date}` : `transfer-${t.id}`
}
</script>

<template>
  <div v-if="transfers.length" class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Trasferimenti</h3>
    </div>
    <div class="table-responsive">
      <table class="table table-hover mb-0">
        <thead>
          <tr>
            <th>Data</th>
            <th>Da conto</th>
            <th>A conto</th>
            <th>Importo</th>
            <th>Note</th>
            <th></th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="t in transfers" :key="rowKey(t)" :class="t.planned ? 'table-secondary' : ''">
            <td>
              {{ formatDate(t.date) }}
              <span v-if="t.planned" class="badge text-bg-secondary">Pianificato</span>
              <span v-else-if="t.adjustment" class="badge text-bg-warning">Aggiustamento</span>
            </td>
            <td>{{ t.from_account?.name ?? '—' }}</td>
            <td>{{ t.to_account?.name ?? '—' }}</td>
            <td>{{ currency(t.amount) }}</td>
            <td>{{ t.note }}</td>
            <td>
              <router-link v-if="!t.planned && t.id" :to="`/transfers/${t.id}/edit`" class="btn btn-primary btn-sm">ℹ</router-link>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
