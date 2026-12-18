<template>
  <div
    v-if="extreme"
    class="light-table-item-scale-rank"
    :title="`${extreme === 'max' ? 'Highest' : 'Lowest'} px/cm on the table`"
  >
    <VBadge>{{ extreme }} · {{ Math.round(item.pixelsPerUnit) }} px/cm</VBadge>
  </div>
</template>

<script setup>
import { computed } from 'vue'
import { scaleRank } from '../adapters/scale'
import VBadge from '@/components/ui/VBadge/VBadge.vue'

const props = defineProps({
  item: {
    type: Object,
    required: true
  },

  spread: {
    type: Object,
    default: null
  }
})

const extreme = computed(() => {
  const rank = scaleRank(props.item.pixelsPerUnit, props.spread)

  if (rank === 1) return 'max'
  if (rank === 0) return 'min'

  return null
})
</script>

<style scoped>
.light-table-item-scale-rank {
  position: absolute;
  top: calc(var(--spacing-xs) / var(--lt-zoom, 1));
  right: calc(var(--spacing-xs) / var(--lt-zoom, 1));
  white-space: nowrap;
  background-color: var(--panel-bg-color);
  border-radius: 4px;
  box-shadow: var(--panel-shadow);
  transform: scale(calc(1 / var(--lt-zoom, 1)));
  transform-origin: top right;
}
</style>
