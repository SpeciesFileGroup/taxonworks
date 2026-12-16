import { ref } from 'vue'
import { OTU } from '@/constants'
import { partitionAll, partitionByGroup } from '../adapters/scale'
import { LABELS } from '../constants'
import { otuStacks } from './useArrange'

export const MATCH_SCALE_BY = [
  { label: 'All', value: 'all', partitions: partitionAll },
  { label: 'By OTU', value: OTU, partitions: otuStacks },
  {
    label: `By ${LABELS.region.toLowerCase()}`,
    value: 'region',
    partitions: partitionByGroup
  }
]

export function useScaleMatch() {
  const isLoading = ref(false)

  async function partitionsBy(value, items) {
    const option = MATCH_SCALE_BY.find((o) => o.value === value)

    isLoading.value = true

    try {
      return await option.partitions(items)
    } finally {
      isLoading.value = false
    }
  }

  return { isLoading, partitionsBy }
}
