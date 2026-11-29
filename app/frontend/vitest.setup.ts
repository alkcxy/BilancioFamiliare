// Node >= 22 ships global localStorage/sessionStorage getters that stay undefined without
// --localstorage-file, and jsdom 26 picks them up, leaving window.localStorage undefined.
// Fall back to an in-memory Storage so tests behave the same on every Node version.
function ensureStorage(key: 'localStorage' | 'sessionStorage'): void {
  const win = window as unknown as Record<string, unknown>
  const existing = win[key] as Storage | undefined
  if (existing && typeof existing.getItem === 'function') {
    Object.defineProperty(globalThis, key, { configurable: true, writable: true, value: existing })
    return
  }
  const map = new Map<string, string>()
  const storage = {
    get length() {
      return map.size
    },
    clear: () => map.clear(),
    getItem: (k: string) => (map.has(k) ? map.get(k)! : null),
    key: (i: number) => [...map.keys()][i] ?? null,
    removeItem: (k: string) => void map.delete(k),
    setItem: (k: string, v: string) => void map.set(k, String(v)),
  } as Storage
  Object.defineProperty(window, key, { configurable: true, writable: true, value: storage })
  Object.defineProperty(globalThis, key, { configurable: true, writable: true, value: storage })
}

ensureStorage('localStorage')
ensureStorage('sessionStorage')
