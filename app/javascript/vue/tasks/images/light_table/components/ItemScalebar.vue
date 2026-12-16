<template>
  <svg
    v-if="canvasPixelsPerUnit"
    class="light-table-item-scalebar"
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
</template>

<script setup>
import { computed } from 'vue'
import { itemCanvasPixelsPerUnit } from '@/components/LightTable'
import { scalebarLabel, useAutoScalebar } from '@/composables'
import VScalebar from '@/components/ui/VScalebar/VScalebar.vue'

const PADDING = 8
const HEIGHT = 32
const BAR_HEIGHT = 4
const WIDTH_RATIO = 0.25

const props = defineProps({
  item: {
    type: Object,
    required: true
  }
})

const canvasPixelsPerUnit = computed(() => itemCanvasPixelsPerUnit(props.item))

const scalebar = useAutoScalebar({
  pixelsToCentimeters: canvasPixelsPerUnit,
  zoom: computed(() => 1),
  targetPx: computed(() => props.item.w * props.item.scale * WIDTH_RATIO)
})
</script>

<style scoped>
.light-table-item-scalebar {
  position: absolute;
  left: 0;
  bottom: 0;
  overflow: visible;
  pointer-events: none;
}
</style>
