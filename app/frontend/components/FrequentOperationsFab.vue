<script setup lang="ts">
import { ref, computed, onUnmounted } from 'vue'
import { operationService } from '../services/operationService'
import { frequentOperations, frequentOperationQuery, FREQUENT_LIMIT } from '../utils/frequentOperations'
import type { FrequentOperation } from '../utils/frequentOperations'
import { currency } from '../utils/format'

const year = new Date().getFullYear()
const open = ref(false)
const loaded = ref(false)
const loading = ref(false)
const failed = ref(false)
const shortcuts = ref<FrequentOperation[]>([])

// fan geometry (rem): wrapper is a square anchored bottom-right, FAB sits in its corner
const WRAPPER = 16
const FAB_OFFSET = 1.5
const FAB_SIZE = 3.5
const RADIUS = 5
const SAT_SIZE = 3.75

const items = computed(() =>
  shortcuts.value.map((s) => ({ ...s, to: frequentOperationQuery(s) })),
)

const positions = computed(() => {
  const n = items.value.length
  const cx = WRAPPER - FAB_OFFSET - FAB_SIZE / 2
  const cy = WRAPPER - FAB_OFFSET - FAB_SIZE / 2
  return items.value.map((item, i) => {
    // fan upward-left: angles 180° (left) .. 270° (up), screen coords (y down)
    const angle = n === 1 ? 225 : 180 + (90 * i) / (n - 1)
    const rad = (angle * Math.PI) / 180
    return {
      ...item,
      style: {
        left: `${cx + RADIUS * Math.cos(rad)}rem`,
        top: `${cy + RADIUS * Math.sin(rad)}rem`,
        width: `${SAT_SIZE}rem`,
        height: `${SAT_SIZE}rem`,
        fontSize: '1.15rem',
      },
    }
  })
})

function initials(name: string): string {
  const words = name.split(/\s+/).filter(Boolean)
  if (!words.length) return ''
  if (words.length === 1) return words[0].slice(0, 2).toUpperCase()
  return words.map((w) => w[0]).join('').slice(0, 2).toUpperCase()
}

async function loadOnce() {
  if (loaded.value) return
  loaded.value = true
  loading.value = true
  try {
    const ops = await operationService.year(year)
    shortcuts.value = frequentOperations(ops, FREQUENT_LIMIT)
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
}

let hideTimer: ReturnType<typeof setTimeout> | null = null

function show() {
  if (hideTimer !== null) {
    clearTimeout(hideTimer)
    hideTimer = null
  }
  open.value = true
  loadOnce()
}

function scheduleHide() {
  if (hideTimer !== null) clearTimeout(hideTimer)
  hideTimer = setTimeout(() => {
    open.value = false
    hideTimer = null
  }, 180)
}

onUnmounted(() => {
  if (hideTimer !== null) clearTimeout(hideTimer)
})
</script>

<template>
  <div
    class="frequent-fab"
    style="position:fixed; bottom:0; right:0; width:16rem; height:16rem; z-index:1040;"
    @mouseenter="show"
    @mouseleave="scheduleHide"
    @focusin="show"
    @focusout="scheduleHide"
  >
    <div v-if="open" class="fan-layer">
      <router-link
        v-for="p in positions"
        :key="p.key"
        :to="p.to"
        class="satellite rounded-circle shadow"
        :class="p.sign === '-' ? 'satellite-out' : 'satellite-in'"
        :style="p.style"
        :title="`${p.typeName} ${p.sign === '-' ? '−' : '+'}${currency(p.amount)}${p.note ? ` — ${p.note}` : ''} (${p.count}×)`"
      >
        {{ initials(p.typeName) }}
        <span class="satellite-count badge rounded-pill">{{ p.count }}</span>
      </router-link>
    </div>

    <div v-if="open && loading" class="fan-status small text-muted">Caricamento…</div>
    <div v-else-if="open && failed" class="fan-status small alert alert-danger py-1 mb-0">
      Impossibile caricare le operazioni frequenti.
    </div>
    <div v-else-if="open && !positions.length" class="fan-status small text-muted">
      Nessuna operazione registrata a {{ year }}.
    </div>

    <router-link
      to="/operations/new"
      class="btn btn-primary rounded-circle shadow"
      style="position:absolute; bottom:1.5rem; right:1.5rem; width:3.5rem; height:3.5rem; font-size:1.75rem; line-height:1; display:flex; align-items:center; justify-content:center;"
      title="Nuova operazione"
    >+</router-link>
  </div>
</template>

<style scoped>
.fan-layer {
  position: absolute;
  inset: 0;
}

.satellite {
  position: absolute;
  transform: translate(-50%, -50%);
  display: flex;
  align-items: center;
  justify-content: center;
  font-weight: 700;
  background: #fff;
  border: 1px solid rgba(0, 0, 0, 0.15);
  text-decoration: none;
  animation: fan-pop 0.15s ease-out;
}

.satellite-out {
  color: #dc3545;
}

.satellite-in {
  color: #198754;
}

.satellite-count {
  position: absolute;
  top: -0.5rem;
  right: -0.5rem;
  font-size: 0.7rem;
  background: #6c757d;
  color: #fff;
}

.fan-status {
  position: absolute;
  bottom: 8rem;
  right: 1rem;
  max-width: 10rem;
  text-align: right;
}

@keyframes fan-pop {
  from {
    opacity: 0;
    scale: 0.4;
  }
  to {
    opacity: 1;
    scale: 1;
  }
}
</style>
