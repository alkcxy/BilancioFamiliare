<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { typeService } from '../services/typeService'
import { useTypeFilterStore } from '../stores/typeFilter'
import { UNCATEGORIZED_TRANSFERS_TYPE_ID } from '../utils/operationsGrouping'
import type { Type } from '../types'

// available: when given, only these categories are listed (e.g. the ones
// actually used in the viewed period); the selection lives in the store.
// withUncategorizedTransfers adds a checkbox that filters the transfers
// without a category (month and year views only: Home has no transfer list).
const props = defineProps<{ available?: Type[]; withUncategorizedTransfers?: boolean }>()
const emit = defineEmits<{ changed: [types: Type[]] }>()

const filterStore = useTypeFilterStore()

const types = ref<Type[]>([])

onMounted(async () => {
  types.value = await typeService.getList()
})

// categories are always listed in alphabetical order
const visibleTypes = computed(() =>
  [...(props.available ?? types.value)].sort((a, b) => a.name.localeCompare(b.name, 'it')),
)

// the sentinel entry travels in the changed payload like a category, so the
// parent handlers keep working unchanged
const uncategorizedEntry: Type = {
  id: UNCATEGORIZED_TRANSFERS_TYPE_ID,
  name: 'Trasferimenti senza categoria',
  description: null,
  master_type_id: null,
  master_type: null,
  created_at: '',
  updated_at: '',
  url: '',
}

function selectedEntries(): Type[] {
  const entries = types.value.filter((x) => filterStore.selectedTypeIds.includes(x.id))
  if (filterStore.selectedTypeIds.includes(UNCATEGORIZED_TRANSFERS_TYPE_ID)) entries.push(uncategorizedEntry)
  return entries
}

function onChange(t: Type) {
  filterStore.toggle(t.id)
  emit('changed', selectedEntries())
}

function onToggleUncategorized() {
  filterStore.toggle(UNCATEGORIZED_TRANSFERS_TYPE_ID)
  emit('changed', selectedEntries())
}
</script>

<template>
  <div class="bg-light rounded p-3 mb-3">
    <h4>Filtri Categorie</h4>
    <div v-for="t in visibleTypes" :key="t.id" class="form-check form-check-inline">
      <input
        :id="`t${t.id}`"
        type="checkbox"
        class="form-check-input"
        :checked="filterStore.selectedTypeIds.includes(t.id)"
        @change="onChange(t)"
      />
      <label :for="`t${t.id}`" class="form-check-label">{{ t.name }}</label>
    </div>
    <div v-if="withUncategorizedTransfers" class="form-check form-check-inline">
      <input
        id="t-uncategorized-transfers"
        type="checkbox"
        class="form-check-input"
        :checked="filterStore.selectedTypeIds.includes(UNCATEGORIZED_TRANSFERS_TYPE_ID)"
        @change="onToggleUncategorized"
      />
      <label for="t-uncategorized-transfers" class="form-check-label">Trasferimenti senza categoria</label>
    </div>
  </div>
</template>
