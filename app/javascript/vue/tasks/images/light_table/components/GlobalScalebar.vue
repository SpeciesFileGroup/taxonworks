<template>
  <div
    v-if="tableScale"
    class="light-table-global-scalebar"
  >
    <template v-if="tableScale.pixelsPerUnit">
      <svg
        class="light-table-global-scalebar__bar"
        :width="scalebar.px + PADDING * 2"
        :height="HEIGHT"
      >
        <VScalebar
          :x="PADDING"
          :y="HEIGHT - PADDING - BAR_HEIGHT"
          :width="scalebar.px"
          :bar-height="BAR_HEIGHT"
          :label="scalebarLabel(scalebar.cm)"
        />
      </svg>
      <span
        v-if="tableScale.scope === TABLE_SCALE_SCOPE.selection"
        class="text-xs subtle light-table-global-scalebar__caption"
      >
        Selection
      </span>
    </template>
    <VBtn
      v-else
      class="light-table-global-scalebar__mixed"
      variant="outline"
      color="default"
      title="The images on the table have different scales, so one scalebar can not measure all of them. Zoom them to a common scale."
      :disabled="isMatching"
      @click="emit('match')"
    >
      {{ isMatching ? 'Matching...' : 'Scales differ · Match scale' }}
    </VBtn>
  </div>
</template>

<script setup>
import { computed } from 'vue'
import { scalebarLabel, useAutoScalebar } from '@/composables'
import { TABLE_SCALE_SCOPE } from '../composables/useTableScale'
import VScalebar from '@/components/ui/VScalebar/VScalebar.vue'
import VBtn from '@/components/ui/VBtn/index.vue'

const PADDING = 16
const HEIGHT = 48
const BAR_HEIGHT = 6
const TARGET_PX = 120

const props = defineProps({
  tableScale: {
    type: Object,
    default: null
  },

  zoom: {
    type: Number,
    required: true
  },

  isMatching: {
    type: Boolean,
    default: false
  }
})

const emit = defineEmits(['match'])

const scalebar = useAutoScalebar({
  pixelsToCentimeters: computed(() => props.tableScale?.pixelsPerUnit),
  zoom: computed(() => props.zoom),
  targetPx: TARGET_PX
})
</script>

<style scoped>
.light-table-global-scalebar {
  position: absolute;
  left: 0;
  bottom: 0;
  display: flex;
  align-items: flex-end;
  pointer-events: none;
}

.light-table-global-scalebar__bar {
  overflow: visible;
}

.light-table-global-scalebar__caption {
  margin-bottom: var(--spacing-sm);
}

.light-table-global-scalebar__mixed {
  margin: var(--spacing-md);
  pointer-events: auto;
}
</style>
