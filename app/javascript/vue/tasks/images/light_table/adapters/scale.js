export function hasScale(item) {
  return !!item.pixelsPerUnit
}

export function partitionAll(items) {
  return [items.map((it) => it.id)]
}

export function partitionByGroup(items) {
  const partitions = new Map()

  items.forEach((it) => {
    if (!partitions.has(it.regionId)) partitions.set(it.regionId, [])
    partitions.get(it.regionId).push(it.id)
  })

  return [...partitions.values()]
}

export function scaleRank(pixelsPerUnit, spread) {
  if (!pixelsPerUnit || !spread || spread.max === spread.min) return null

  return (pixelsPerUnit - spread.min) / (spread.max - spread.min)
}

export function scaleTargets(items, selectedIds = []) {
  const ids = new Set(selectedIds)
  const selected = items.filter((it) => ids.has(it.id) && hasScale(it))

  return selected.length ? selected : items.filter(hasScale)
}
