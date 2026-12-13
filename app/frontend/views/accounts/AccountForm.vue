<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { accountService } from '../../services/accountService'
import { userService } from '../../services/userService'
import type { Account, AccountKind, User } from '../../types'
import { formatItAmount, parseItAmount } from '../../utils/format'

const openingBalanceText = ref('')
function syncOpeningText() {
  openingBalanceText.value = formatItAmount(account.value.opening_balance)
}
function onOpeningBalanceInput(e: Event) {
  openingBalanceText.value = (e.target as HTMLInputElement).value
  const n = parseItAmount(openingBalanceText.value)
  if (n !== null) account.value.opening_balance = n
}
function onOpeningBalanceBlur() {
  syncOpeningText()
}

const route = useRoute()
const router = useRouter()

const isEdit = computed(() => !!route.params.id)
const account = ref<Partial<Account>>({ name: '', iban: '', kind: 'bank', allow_negative: false, opening_balance: 0, opening_date: '2027-01-01', user_id: null, description: '' })
const users = ref<User[]>([])
const submitted = ref(false)
const errors = ref<string[]>([])

const kinds: { value: AccountKind; label: string }[] = [
  { value: 'bank', label: 'Banca / carta' },
  { value: 'cash', label: 'Contanti' },
  { value: 'investment', label: 'Investimento (broker)' },
]

onMounted(async () => {
  users.value = await userService.getList()
  if (isEdit.value) {
    account.value = await accountService.get(route.params.id as string)
  }
  syncOpeningText()
})

async function submit() {
  submitted.value = true
  errors.value = []

  if (!account.value.name?.trim()) {
    errors.value.push('Il nome è obbligatorio.')
    return
  }

  const payload = {
    name: account.value.name,
    iban: account.value.iban?.trim() || null,
    kind: account.value.kind ?? 'bank',
    allow_negative: account.value.allow_negative ?? false,
    opening_balance: account.value.opening_balance ?? 0,
    opening_date: account.value.opening_date || '2027-01-01',
    user_id: account.value.user_id ?? null,
    description: account.value.description?.trim() || null,
  }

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
        <label for="account-name" class="col-sm-2 col-form-label required-star">Nome</label>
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
        <label for="account-kind" class="col-sm-2 col-form-label">Tipo</label>
        <div class="col-sm-10">
          <select id="account-kind" v-model="account.kind" class="form-select">
            <option v-for="k in kinds" :key="k.value" :value="k.value">{{ k.label }}</option>
          </select>
        </div>
      </div>

      <div class="row mb-3">
        <label for="account-owner" class="col-sm-2 col-form-label">Appartiene a</label>
        <div class="col-sm-10">
          <select id="account-owner" v-model="account.user_id" class="form-select">
            <option :value="null">Nessuno</option>
            <option v-for="u in users" :key="u.id" :value="u.id">{{ u.name }}</option>
          </select>
        </div>
      </div>

      <div class="row mb-3">
        <label for="account-opening-balance" class="col-sm-2 col-form-label required-star">Saldo iniziale</label>
        <div class="col-sm-10">
          <input id="account-opening-balance" :value="openingBalanceText" @input="onOpeningBalanceInput" @blur="onOpeningBalanceBlur" type="text" inputmode="decimal" class="form-control" />
        </div>
      </div>

      <div class="row mb-3">
        <label for="account-opening-date" class="col-sm-2 col-form-label required-star">Tracciamento dal</label>
        <div class="col-sm-10">
          <input id="account-opening-date" v-model="account.opening_date" type="date" class="form-control" />
          <div class="form-text">I movimenti prima di questa data sono assorbiti nel saldo iniziale.</div>
        </div>
      </div>

      <div class="row mb-3">
        <div class="offset-sm-2 col-sm-10">
          <div class="form-check">
            <input id="account-allow-negative" v-model="account.allow_negative" type="checkbox" class="form-check-input" />
            <label for="account-allow-negative" class="form-check-label">Consenti saldo negativo (es. fido)</label>
          </div>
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
          <button type="submit" class="btn btn-primary">Salva</button>
          <router-link to="/accounts" class="btn btn-secondary ms-2">Annulla</router-link>
        </div>
      </div>
    </form>
  </div>
</template>
