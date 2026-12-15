<template>
  <VBtn
    circle
    color="primary"
    :disabled="disabled"
    @click="() => openUnify(false)"
    @contextmenu.prevent="() => openUnify(true)"
    :title="title"
  >
    <VIcon
      name="merge"
      x-small
    />
  </VBtn>
</template>

<script setup>
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'
import { RouteNames } from '@/routes/routes'
import { computed } from 'vue'
import { ID_PARAM_FOR } from '@/components/radials/filter/constants/idParams.js'

const MIN_IDS = 2

const props = defineProps({
  ids: {
    type: Array,
    default: () => []
  },

  model: {
    type: String,
    required: true
  },

  // The unify task to open, defaults to Unify objects, which unifies
  // exactly 2 objects. `max` is only raised by naming a task that accepts
  // more, e.g. { route: RouteNames.UnifyPeople, max: 10 }.
  target: {
    type: Object,
    default: undefined
  }
})

const unifyTarget = computed(() => {
  const { route, idParam, max } = props.target ?? {}

  return {
    route: route ?? RouteNames.UnifyObjects,
    idParam: idParam ?? ID_PARAM_FOR[props.model],
    max: route ? (max ?? MIN_IDS) : MIN_IDS
  }
})

const disabled = computed(
  () =>
    !unifyTarget.value.idParam ||
    props.ids.length < MIN_IDS ||
    props.ids.length > unifyTarget.value.max
)

const title = computed(() =>
  unifyTarget.value.max === MIN_IDS
    ? 'Unify objects'
    : `Unify objects (select ${MIN_IDS}-${unifyTarget.value.max})`
)

function openUnify(newTab) {
  const { route, idParam } = unifyTarget.value
  const params = props.ids.map((id) => `${idParam}[]=${id}`).join('&')

  window.open(`${route}?${params}`, newTab ? '_blank' : '_self')
}
</script>
