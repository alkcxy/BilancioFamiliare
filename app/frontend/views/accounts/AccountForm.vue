<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { accountService } from '../../services/accountService'
import type { Account } from '../../types'

const route = useRoute()
const router = useRouter()

const isEdit = computed(() => !!route.params.id)
const account = ref<Partial<Account>>({ name: '', iban: '', cash: false, description: '' })
const submitted = ref(false)
const errors = ref<string[]>([])

onMounted(async () => {
  if (isEdit.value) {
    account.value = await accountService.get(route.params.id as string)
  }
})

async function submit() {
  submitted.value = true
  errors.value = []

  if (!account.value.name?.trim()) {
    errors.value.push('Il nome è obbligatorio.')
    return
  }

  const payload = { name: account.value.name, iban: account.value.iban?.trim() || null, cash: account.value.cash ?? false, description: account.value.description?.trim() || null }

  try {
    if (isEdit.value) {
      await accountService.put(route.params.id as string, payload)
    } else {
      await accountService.post(payload)
    }
    router.push('/accounts')
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore di salvataggio.')
  }
}
</script>

<template>
  <div>
    <h1>{{ isEdit ? 'Modifica conto' : 'Nuovo conto' }}</h1>
    <div v-if="errors.length" class="alert alert-danger">
      <p v-for="e in errors" :key="e" class="mb-0">{{ e }}</p>
    </div>
    <form novalidate @submit.prevent="submit">
      <div class="row mb-3">
        <label for="account-name" class="col-sm-2 col-form-label">Nome</label>
        <div class="col-sm-10">
          <input id="account-name" v-model="account.name" type="text" class="form-control" required />
          <div v-if="submitted && !account.name?.trim()" class="alert alert-danger mt-1 mb-0 py-1">
            Il campo è obbligatorio.
          </div>
        </div>
      </div>

      <div class="row mb-3">
        <label for="account-iban" class="col-sm-2 col-form-label">IBAN</label>
        <div class="col-sm-10">
          <input id="account-iban" v-model="account.iban" type="text" class="form-control"
                 placeholder="IT60X0542811101000000123456" maxlength="34" />
        </div>
      </div>

      <div class="row mb-3">
        <label for="account-description" class="col-sm-2 col-form-label">Descrizione</label>
        <div class="col-sm-10">
          <textarea id="account-description" v-model="account.description" class="form-control" rows="2"
                    maxlength="4000" placeholder="Opzionale"></textarea>
        </div>
      </div>

      <div class="row mb-3">
        <div class="offset-sm-2 col-sm-10">
          <div class="form-check">
            <input id="account-cash" v-model="account.cash" type="checkbox" class="form-check-input" />
            <label for="account-cash" class="form-check-label">Contanti</label>
          </div>
        </div>
      </div>

      <div class="row mb-3">
        <div class="offset-sm-2 col-sm-10">
          <button type="submit" class="btn btn-primary">Salva</button>
          <router-link to="/accounts" class="btn btn-secondary ms-2">Annulla</router-link>
        </div>
      </div>
    </form>
  </div>
</template>
