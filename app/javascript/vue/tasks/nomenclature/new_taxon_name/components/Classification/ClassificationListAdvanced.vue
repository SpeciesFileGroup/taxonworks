<template>
  <autocomplete
    ref="autocompleteRef"
    :array-list="lists.all"
    label="name"
    time="0"
    placeholder="Search"
    @get-item="emit('select', $event)"
    param="term"
  />
</template>

<script setup>
import { onMounted, useTemplateRef } from 'vue'
import Autocomplete from '@/components/ui/Autocomplete.vue'

const props = defineProps({
  lists: {
    type: Object,
    required: true
  }
})

const emit = defineEmits(['select'])

const autocompleteRef = useTemplateRef('autocompleteRef')

onMounted(() => {
  autocompleteRef.value?.setFocus()
})
</script>
