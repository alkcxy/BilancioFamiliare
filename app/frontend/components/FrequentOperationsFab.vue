<script setup lang="ts">
import { ref, computed, onMounted, onUnmounted } from 'vue'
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
const root = ref<HTMLElement | null>(null)

// wavy vertical column (rem) above the FAB, inside the hover wrapper
const WRAPPER_W = 20
const WRAPPER_H = 22
const FAB_OFFSET = 1.5
const FAB_SIZE = 3.5
const STEP_Y = 3.25 // vertical distance between consecutive satellites
const WAVE = 1.5 // alternating horizontal offset

const items = computed(() =>
  shortcuts.value.map((s) => ({ ...s, to: frequentOperationQuery(s) })),
)

const positions = computed(() => {
  const cx = WRAPPER_W - FAB_OFFSET - FAB_SIZE / 2
  const cy = WRAPPER_H - FAB_OFFSET - FAB_SIZE / 2
  return items.value.map((item, i) => ({
    ...item,
    style: {
      // satellite 0 is closest to the FAB; the column climbs with a side-to-side wave
      left: `${cx + (i % 2 === 0 ? -WAVE : WAVE)}rem`,
      top: `${cy - (i + 1) * STEP_Y}rem`,
      transform: 'translate(-100%, -50%)',
    },
  }))
})

async function loadOnce() {
  if (loaded.value) return
  loaded.value = true
  loading.value = true
  try {
    const ops = await operationService.year(year)
    shortcuts.value = frequentOperations(ops, FREQUENT_LIMIT)
  } catch {
    failed.value = true
    loaded.value = false // retry on the next hover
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

// close only when the pointer/focus really leaves the FAB + fan group
function onLeave(e: MouseEvent | FocusEvent) {
  const to = e.relatedTarget
  if (to instanceof Node && root.value?.contains(to)) return
  scheduleHide()
}

function closeMenu() {
  if (hideTimer !== null) {
    clearTimeout(hideTimer)
    hideTimer = null
  }
  open.value = false
}

// touch: first tap on the FAB only opens the menu, second tap navigates
function onFabClick(e: MouseEvent) {
  if (!open.value) {
    e.preventDefault()
    show()
  }
}

function onDocPointer(e: Event) {
  if (!open.value) return
  const t = e.target
  if (t instanceof Node && root.value?.contains(t)) return
  closeMenu()
}

onMounted(() => {
  document.addEventListener('click', onDocPointer)
  document.addEventListener('touchstart', onDocPointer)
})

onUnmounted(() => {
  document.removeEventListener('click', onDocPointer)
  document.removeEventListener('touchstart', onDocPointer)
  if (hideTimer !== null) clearTimeout(hideTimer)
})
</script>

<template>
  <div
    ref="root"
    class="frequent-fab"
    style="position:fixed; bottom:0; right:0; width:20rem; height:22rem; z-index:1040; pointer-events:none;"
    @focusin="show"
    @focusout="onLeave"
    @keydown.esc="closeMenu"
    @click.capture="onFabClick"
  >
    <Transition name="fan">
      <div
        v-if="open"
        class="fan-layer"
        style="pointer-events:none;"
        role="menu"
        aria-label="Operazioni frequenti"
        @mouseenter="show"
        @mouseleave="onLeave"
      >
        <router-link
          v-for="p in positions"
          :key="p.key"
          :to="p.to"
          class="satellite rounded-pill shadow"
          :class="p.sign === '-' ? 'satellite-out' : 'satellite-in'"
          :style="p.style"
          :title="`${p.typeName} ${p.sign === '-' ? '−' : '+'}${currency(p.amount)}${p.note ? ` — ${p.note}` : ''} (${p.count}×)`"
        >
          {{ p.typeName }} {{ p.sign === '-' ? '−' : '+' }}{{ currency(p.amount) }}
        </router-link>
      </div>
    </Transition>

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
      style="position:absolute; bottom:1.5rem; right:1.5rem; width:3.5rem; height:3.5rem; font-size:1.75rem; line-height:1; display:flex; align-items:center; justify-content:center; pointer-events:auto;"
      title="Nuova operazione"
      :aria-expanded="open"
      @mouseenter="show"
      @mouseleave="onLeave"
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
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  padding: 0.4rem 0.8rem;
  font-size: 0.9rem;
  font-weight: 600;
  white-space: nowrap;
  max-width: 12rem;
  overflow: hidden;
  text-overflow: ellipsis;
  pointer-events: auto;
  background: #fff;
  border: 1px solid rgba(0, 0, 0, 0.15);
  text-decoration: none;
}

.satellite-out {
  color: #dc3545;
}

.satellite-in {
  color: #198754;
}

.fan-status {
  position: absolute;
  top: 1rem;
  left: 1rem;
  max-width: 10rem;
  text-align: left;
  pointer-events: none;
}

.fan-enter-active,
.fan-leave-active {
  transition: opacity 0.18s ease, scale 0.18s ease;
  transform-origin: bottom right;
}

.fan-enter-from,
.fan-leave-to {
  opacity: 0;
  scale: 0.85;
}
</style>
