<template>
  <VBtn
    color="primary"
    :disabled="!personId || added"
    :title="title"
    @click="emit('add', personId)"
  >
    Me
  </VBtn>
</template>

<script setup>
import VBtn from '@/components/ui/VBtn/index.vue'
import { getCurrentUserPersonId } from '@/helpers'
import { computed } from 'vue'

// Adds the current user's linked Person as a georeferencer. Size it like VBtn (e.g. `small`).
const props = defineProps({
  // True when the current user's Person is already a georeferencer
  added: {
    type: Boolean,
    default: false
  }
})

const emit = defineEmits(['add'])

const personId = getCurrentUserPersonId()

const title = computed(() => {
  if (!personId) {
    return 'Your user account is not linked to a person (set it in your account settings)'
  }

  return props.added
    ? 'You are already a georeferencer'
    : 'Add yourself as a georeferencer'
})
</script>
