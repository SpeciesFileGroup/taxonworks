<template>
  <VBtn
    v-if="!createdSourceID"
    color="create"
    icon
    variant="tonal"
    title="Add to project"
    aria-label="Add to project"
    @click="addToProject"
  >
    <IconFolderInput class="w-4 h-4" />
  </VBtn>

  <VBtn
    v-else
    color="destroy"
    icon
    variant="tonal"
    title="Remove from project"
    aria-label="Remove from project"
    @click="removeFromProject"
  >
    <IconFolderOutput class="w-4 h-4" />
  </VBtn>
</template>

<script setup>
import { ref, watch } from 'vue'
import { ProjectSource } from '@/routes/endpoints'
import VBtn from '@/components/ui/VBtn/index.vue'
import IconFolderInput from '@/components/Icon/IconFolderInput.vue'
import IconFolderOutput from '@/components/Icon/IconFolderOutput.vue'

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
