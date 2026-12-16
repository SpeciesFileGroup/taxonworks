<template>
  <div
    v-if="rank !== null"
    class="light-table-item-scale-rank"
    :title="`${Math.round(item.pixelsPerUnit)} px/cm, ${Math.round(rank * 100)}% between the lowest and highest resolution on the table`"
  >
    <div
      class="light-table-item-scale-rank__fill"
      :style="{ height: `${rank * 100}%` }"
    />
    <VBadge
      v-if="extreme"
      class="light-table-item-scale-rank__tag"
    >
      {{ extreme }}
    </VBadge>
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

const rank = computed(() => scaleRank(props.item.pixelsPerUnit, props.spread))

const extreme = computed(() => {
  if (rank.value === 1) return 'max'
  if (rank.value === 0) return 'min'

  return null
})
</script>

<style scoped>
.light-table-item-scale-rank {
  position: absolute;
  top: 0;
  right: 0;
  bottom: 0;
  display: flex;
  flex-direction: column;
  justify-content: flex-end;
  width: 6px;
  background: var(--bg-muted);
}

.light-table-item-scale-rank__fill {
  background: var(--text-muted-color);
}

.light-table-item-scale-rank__tag {
  position: absolute;
  top: 4px;
  right: 10px;
}
</style>
