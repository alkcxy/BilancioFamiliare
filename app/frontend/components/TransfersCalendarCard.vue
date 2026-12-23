<script setup lang="ts">
import { ref } from 'vue'
import { currency, formatDate } from '../utils/format'
import type { CalendarTransfer } from '../types'

defineProps<{ transfers: CalendarTransfer[] }>()
const emit = defineEmits<{
  destroy: [id: number]
  realize: [payload: { id: number; date: string }]
  suppress: [payload: { id: number; date: string }]
}>()

const activeNote = ref<number | null>(null)

function toggleNote(id: number) {
  activeNote.value = activeNote.value === id ? null : id
}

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
      <table class="table table-hover mb-0" @click="activeNote = null">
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
            <td>
              <div v-if="t.note && !t.planned && t.id" style="position:relative">
                <button type="button" class="btn btn-info btn-sm" @click.stop="toggleNote(t.id)">Note</button>
                <div
                  v-if="activeNote === t.id"
                  class="card shadow"
                  style="position:absolute;z-index:1050;min-width:200px;max-width:320px;left:0;top:110%"
                >
                  <div class="card-body p-2">
                    <small style="white-space:pre-wrap">{{ t.note }}</small>
                  </div>
                </div>
              </div>
            </td>
            <td>
              <div class="d-flex flex-wrap gap-1 align-items-center">
                <template v-if="!t.planned && t.id">
                  <router-link :to="`/transfers/${t.id}/edit`" class="btn btn-warning btn-sm" title="Modifica il trasferimento">✏</router-link>
                  <button type="button" class="btn btn-danger btn-sm" title="Elimina il trasferimento" @click="emit('destroy', t.id)">🗑</button>
                </template>
                <template v-else-if="t.planned && t.master_id != null">
                  <span class="badge text-bg-secondary" title="Occorrenza prevista dalla ricorrenza">prevista</span>
                  <button
                    type="button"
                    class="btn btn-success btn-sm"
                    title="Conferma come trasferimento reale"
                    @click="emit('realize', { id: t.master_id, date: t.date })"
                  >✓</button>
                  <button
                    type="button"
                    class="btn btn-danger btn-sm"
                    title="Elimina questa occorrenza prevista"
                    @click="emit('suppress', { id: t.master_id, date: t.date })"
                  >🗑</button>
                </template>
              </div>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
