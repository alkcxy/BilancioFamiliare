import type { Type } from '../types'

// Selectable categories, listed in alphabetical order: disabled types and
// master (parent) types are excluded, like the operation form does.
export function selectableTypes(types: Type[]): Type[] {
  const parentIds = new Set<number>()
  for (const t of types) {
    if (t.master_type_id !== null && t.master_type_id !== t.id) parentIds.add(t.master_type_id)
  }
  return types
    .filter((t) => t.disabled !== true && !parentIds.has(t.id))
    .sort((a, b) => a.name.localeCompare(b.name, 'it'))
}

export function typeOptionLabel(t: Type): string {
  if (!t.master_type || t.master_type.id === t.id) return t.name
  return `${t.master_type.name} > ${t.name}`
}
