<template>
  <VBtn
    v-if="!createdSourceID"
    color="create"
    circle
    title="Add to project"
    aria-label="Add to project"
    @click="addToProject"
  >
    <VIcon
      name="folderArrowDown"
      x-small
    />
  </VBtn>

  <VBtn
    v-else
    color="destroy"
    circle
    title="Remove from project"
    aria-label="Remove from project"
    @click="removeFromProject"
  >
    <VIcon
      name="folderArrowUp"
      x-small
    />
  </VBtn>
</template>

<script setup>
import { ref, watch } from 'vue'
import { ProjectSource } from '@/routes/endpoints'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'

const props = defineProps({
  id: {
    type: [Number, String],
    required: true
  },

  projectSourceId: {
    type: [Number, String],
    default: undefined
  }
})

// failed: the add or remove was refused (AjaxCall shows why); the Source may
// be in, or out of, the project already
const emit = defineEmits(['added', 'removed', 'failed'])

const createdSourceID = ref(undefined)

// The Source is read when the button is clicked: `id` may change (the
// button reused for another Source) before the request returns.
const addToProject = () => {
  const sourceId = props.id
  const payload = {
    project_source: {
      source_id: sourceId
    }
  }

  ProjectSource.create(payload)
    .then(({ body }) => {
      if (props.id === sourceId) createdSourceID.value = body.id
      emit('added', { sourceId, projectSourceId: body.id })
      TW.workbench.alert.create(
        'Source was added to project successfully',
        'notice'
      )
    })
    .catch(() => emit('failed', { sourceId }))
}

const removeFromProject = () => {
  const sourceId = props.id
  ProjectSource.destroy(createdSourceID.value)
    .then((_) => {
      if (props.id === sourceId) createdSourceID.value = undefined
      emit('removed', { sourceId })
      TW.workbench.alert.create(
        'Source was removed from project successfully',
        'notice'
      )
    })
    .catch(() => emit('failed', { sourceId }))
}

watch(
  () => props.projectSourceId,
  (newVal) => {
    createdSourceID.value = newVal
  },
  { immediate: true }
)
</script>
