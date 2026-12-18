<template>
  <VBtn
    tooltip-placement="top"
    variant="outline"
    color="default"
    :title="`Zoom the ${scopeLabel} so that their scalebars match`"
    :disabled="!hasScale || isLoading"
    @click.stop="(e) => menuRef.openBelow(e.currentTarget)"
  >
    {{ isLoading ? 'Matching...' : 'Match scale' }}
    <VIcon
      class="margin-xsmall-left"
      name="arrowDown"
      xx-small
    />
  </VBtn>
  <LightTableMenu ref="menuRef">
    <LightTableMenuItem
      v-for="option in MATCH_SCALE_BY"
      :key="option.value"
      :label="option.label"
      @click="match(option.value)"
    />
  </LightTableMenu>
</template>

<script setup>
import { ref, computed } from 'vue'
import { LightTableMenu, LightTableMenuItem } from '@/components/LightTable'
import { hasScale as itemHasScale } from '../adapters/scale'
import { MATCH_SCALE_BY, useScaleMatch } from '../composables/useScaleMatch'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'

const props = defineProps({
  items: {
    type: Array,
    default: () => []
  },

  selectedIds: {
    type: Array,
    default: () => []
  }
})

const emit = defineEmits(['match'])

const menuRef = ref(null)
const { isLoading, partitionsBy } = useScaleMatch()

const targetItems = computed(() => {
  if (!props.selectedIds.length) return props.items

  const ids = new Set(props.selectedIds)

  return props.items.filter((it) => ids.has(it.id))
})

const hasScale = computed(() => props.items.some(itemHasScale))

const scopeLabel = computed(() =>
  props.selectedIds.length ? 'selected images' : 'images'
)

async function match(value) {
  const items = targetItems.value.filter(itemHasScale)

  if (!items.length) {
    TW.workbench.alert.create(
      `None of the ${scopeLabel.value} has a scale.`,
      'notice'
    )
    return
  }

  try {
    emit('match', await partitionsBy(value, items))
  } catch {
    TW.workbench.alert.create('Scales could not be matched.', 'error')
  }
}
</script>
