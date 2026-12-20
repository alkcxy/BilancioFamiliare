<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { typeService } from '../services/typeService'
import { useTypeFilterStore } from '../stores/typeFilter'
import type { Type } from '../types'

// available: when given, only these categories are listed (e.g. the ones
// actually used in the viewed period); the selection lives in the store
const props = defineProps<{ available?: Type[] }>()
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

function onChange(t: Type) {
  filterStore.toggle(t.id)
  emit('changed', types.value.filter((x) => filterStore.selectedTypeIds.includes(x.id)))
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
  </div>
</template>
