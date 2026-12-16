import { computed, toValue } from 'vue'

export const TABLE_SCALE_SCOPE = {
  table: 'table',
  selection: 'selection'
}

export function useTableScale({ lightTable, selectedIds }) {
  return computed(() => {
    const table = toValue(lightTable)

    if (!table?.scalableItems().length) return null

    const shared = table.sharedCanvasPixelsPerUnit()

    if (shared) {
      return { pixelsPerUnit: shared, scope: TABLE_SCALE_SCOPE.table }
    }

    const ids = toValue(selectedIds)
    const selectionShared =
      table.scalableItems(ids).length && table.sharedCanvasPixelsPerUnit(ids)

    if (selectionShared) {
      return {
        pixelsPerUnit: selectionShared,
        scope: TABLE_SCALE_SCOPE.selection
      }
    }

    return { pixelsPerUnit: null, scope: null }
  })
}
