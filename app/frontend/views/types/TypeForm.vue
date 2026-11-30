<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { typeService } from '../../services/typeService'
import { entriesToLimitJson, extractLimitExtras, limitJsonToEntries, validateLimitEntries, type SpendingLimitEntry } from '../../utils/spendingLimit'
import type { Type } from '../../types'

const route = useRoute()
const router = useRouter()

const isEdit = computed(() => !!route.params.id)
const type = ref<Partial<Type>>({ active: true, income: false })
const deactivate = computed({
  get: () => type.value.active === false,
  set: (v: boolean) => {
    type.value.active = !v
  },
})
const allTypes = ref<Type[]>([])
const limitEntries = ref<SpendingLimitEntry[]>([])
const limitExtras = ref<Record<string, unknown>>({})
const submitted = ref(false)
const errors = ref<string[]>([])

onMounted(async () => {
  allTypes.value = await typeService.getList()
  if (isEdit.value) {
    const data = await typeService.get(route.params.id as string)
    type.value = { ...data }
    limitEntries.value = limitJsonToEntries(data.spending_limit)
    limitExtras.value = extractLimitExtras(data.spending_limit)
  }
})

function addLimitEntry() {
  const now = new Date()
  limitEntries.value.push({ year: now.getFullYear(), month: now.getMonth() + 1, amount: 0 })
}

function removeLimitEntry(i: number) {
  limitEntries.value.splice(i, 1)
}

async function submit() {
  submitted.value = true
  errors.value = []

  if (!type.value.name?.trim()) {
    errors.value.push('Il nome è obbligatorio.')
    return
  }

  const limitErrors = validateLimitEntries(limitEntries.value)
  if (limitErrors.length) {
    errors.value.push(...limitErrors)
    return
  }
  const limitJson = entriesToLimitJson(limitEntries.value, limitExtras.value)
  // on edit, no rows means "clear the limit": send {} so the server overwrites the column
  type.value.spending_limit = limitJson ?? (isEdit.value ? {} : undefined)

  const payload = {
    name: type.value.name,
    description: type.value.description,
    master_type_id: type.value.master_type_id,
    spending_roof: type.value.spending_roof,
    spending_limit: type.value.spending_limit,
    active: type.value.active !== false,
    income: type.value.income === true,
  }

  const saved = isEdit.value
    ? await typeService.put(route.params.id as string, payload)
    : await typeService.post(payload)

  router.push(`/types/${saved.id}`)
}
</script>

<template>
  <div>
    <h1>{{ isEdit ? 'Modifica categoria' : 'Nuova categoria' }}</h1>
    <div v-if="errors.length" class="alert alert-danger">
      <p v-for="e in errors" :key="e" class="mb-0">{{ e }}</p>
    </div>
    <form novalidate @submit.prevent="submit">
      <div class="row mb-3">
        <label for="type-name" class="col-sm-2 col-form-label">Nome</label>
        <div class="col-sm-10">
          <input id="type-name" v-model="type.name" type="text" class="form-control" required />
          <div v-if="submitted && !type.name?.trim()" class="alert alert-danger mt-1 mb-0 py-1">
            Il campo è obbligatorio.
          </div>
        </div>
      </div>

      <div class="row mb-3">
        <div class="col-sm-10 offset-sm-2">
          <div class="form-check ps-0">
            <input id="type-active" v-model="deactivate" type="checkbox" class="form-check-input" />
            <label for="type-active" class="form-check-label">Disattiva</label>
          </div>
          <div class="form-check ps-0 mt-2">
            <input id="type-income" v-model="type.income" type="checkbox" class="form-check-input" />
            <label for="type-income" class="form-check-label">Introiti</label>
          </div>
        </div>
      </div>

      <div class="row mb-3">
        <label for="type-description" class="col-sm-2 col-form-label">Descrizione</label>
        <div class="col-sm-10">
          <textarea id="type-description" v-model="type.description" class="form-control" />
        </div>
      </div>

      <div class="row mb-3">
        <label for="type-master" class="col-sm-2 col-form-label">Tipo padre</label>
        <div class="col-sm-10">
          <input
            id="type-master"
            v-model.number="type.master_type_id"
            type="number" step="1" min="1"
            class="form-control" list="master_list"
          />
          <datalist id="master_list">
            <option v-for="t in allTypes" :key="t.id" :value="t.id">{{ t.name }}</option>
          </datalist>
        </div>
      </div>

      <div class="row mb-3">
        <label for="type-roof" class="col-sm-2 col-form-label">Tetto di Spesa Mensile</label>
        <div class="col-sm-10">
          <input id="type-roof" v-model.number="type.spending_roof" type="number" step="0.1" class="form-control" />
        </div>
      </div>

      <div class="row mb-3">
        <label class="col-sm-2 col-form-label">Tetto di spesa datato (spending limit)</label>
        <div class="col-sm-10">
          <p class="text-muted small">
            Voci con data di inizio validità: da quel mese in poi il tetto è l'importo indicato.
            Se presente, ha precedenza sul tetto mensualle.
          </p>
          <div v-for="(e, i) in limitEntries" :key="i" class="d-flex gap-2 mb-2 align-items-center">
            <input v-model.number="e.year" type="number" min="2000" class="form-control form-control-sm" style="max-width: 110px" title="Anno" placeholder="Anno" />
            <input v-model.number="e.month" type="number" min="1" max="12" class="form-control form-control-sm" style="max-width: 90px" title="Mese" placeholder="Mese" />
            <input v-model.number="e.amount" type="number" min="0" step="0.01" class="form-control form-control-sm" title="Importo" placeholder="Importo €" />
            <button type="button" class="btn btn-danger btn-sm" @click="removeLimitEntry(i)">🗑</button>
          </div>
          <button type="button" class="btn btn-outline-primary btn-sm" @click="addLimitEntry">+ Aggiungi voce</button>
        </div>
      </div>

      <div class="row mb-3">
        <div class="offset-sm-2 col-sm-10">
          <button type="submit" class="btn btn-primary w-100 d-sm-inline-block">Salva</button>
          <router-link v-if="isEdit" :to="`/types/${route.params.id}`" class="btn btn-secondary ms-2">
            Annulla
          </router-link>
        </div>
      </div>
    </form>
  </div>
</template>
