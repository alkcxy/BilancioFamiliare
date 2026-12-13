<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { withdrawalService } from '../../services/withdrawalService'
import { userService } from '../../services/userService'
import { accountService } from '../../services/accountService'
import { useAuthStore } from '../../stores/auth'
import type { User, Account } from '../../types'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const isEdit = computed(() => !!route.params.id)

const date = ref(new Date().toISOString().slice(0, 10))
const userId = ref<number | null>(null)
const amount = ref<number | null>(null)
const note = ref('')
const complete = ref(false)
const archive = ref(false)
const accountId = ref<number | null>(null)
const users = ref<User[]>([])
const accounts = ref<Account[]>([])
const submitted = ref(false)
const errors = ref<string[]>([])

onMounted(async () => {
  const [userList, accountList] = await Promise.all([userService.getList(), accountService.getList()])
  users.value = userList
  accounts.value = accountList
  if (isEdit.value) {
    const w = await withdrawalService.get(route.params.id as string)
    date.value = `${w.year}-${String(w.month).padStart(2, '0')}-${String(w.day).padStart(2, '0')}`
    userId.value = w.user_id
    amount.value = w.amount
    note.value = w.note
    complete.value = w.complete
    archive.value = w.archive
    accountId.value = w.account_id
  } else {
    userId.value = auth.currentUser?.id ?? null
  }
})

async function submit() {
  submitted.value = true
  errors.value = []
  if (!date.value) errors.value.push('La data è obbligatoria.')
  if (!userId.value) errors.value.push('L\'utente è obbligatorio.')
  if (errors.value.length) return

  const payload = {
    date: date.value,
    user_id: userId.value!,
    amount: amount.value ?? 0,
    note: note.value,
    complete: complete.value,
    archive: archive.value,
    account_id: accountId.value,
  }

  try {
    const saved = isEdit.value
      ? await withdrawalService.put(route.params.id as string, payload)
      : await withdrawalService.post(payload)

    router.push(`/withdrawals/${saved.id}`)
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore di salvataggio.')
  }
}
</script>

<template>
  <div>
    <h1>{{ isEdit ? 'Modifica prelievo' : 'Nuovo prelievo' }}</h1>
    <div v-if="errors.length" class="alert alert-danger">
      <p v-for="e in errors" :key="e" class="mb-0">{{ e }}</p>
    </div>
    <form novalidate @submit.prevent="submit">
      <div class="row mb-3">
        <label for="wd-date" class="col-sm-2 col-form-label required-star">Data</label>
        <div class="col-sm-10">
          <input id="wd-date" v-model="date" type="date" class="form-control" required />
        </div>
      </div>
      <div class="row mb-3">
        <label for="wd-user" class="col-sm-2 col-form-label required-star">Utente</label>
        <div class="col-sm-10">
          <select id="wd-user" v-model.number="userId" class="form-control" required>
            <option v-for="u in users" :key="u.id" :value="u.id">{{ u.name }}</option>
          </select>
        </div>
      </div>
      <div class="row mb-3">
        <label for="wd-amount" class="col-sm-2 col-form-label">Prelevati</label>
        <div class="col-sm-10">
          <input id="wd-amount" v-model.number="amount" type="number" step="0.1" class="form-control" />
        </div>
      </div>
      <div class="row mb-3">
        <label for="wd-account" class="col-sm-2 col-form-label">Conto</label>
        <div class="col-sm-10">
          <select id="wd-account" v-model.number="accountId" class="form-control">
            <option :value="null">Nessun conto</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
        </div>
      </div>
      <div class="row mb-3">
        <label for="wd-note" class="col-sm-2 col-form-label">Note</label>
        <div class="col-sm-10">
          <textarea id="wd-note" v-model="note" class="form-control" maxlength="4000" />
        </div>
      </div>
      <div class="form-check mb-2">
        <input id="complete" v-model="complete" type="checkbox" class="form-check-input" />
        <label for="complete" class="form-check-label">Completato</label>
      </div>
      <div class="form-check mb-3">
        <input id="archive" v-model="archive" type="checkbox" class="form-check-input" />
        <label for="archive" class="form-check-label">Archiviato</label>
      </div>
      <button type="submit" class="btn btn-primary">Salva</button>
      <router-link v-if="isEdit" :to="`/withdrawals/${route.params.id}`" class="btn btn-secondary ms-2">
        Annulla
      </router-link>
    </form>
  </div>
</template>
