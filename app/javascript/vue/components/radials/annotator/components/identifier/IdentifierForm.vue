<template>
  <div>
    <div class="field separate-top">
      <input
        class="normal-input full_width"
        placeholder="Identifier"
        type="text"
        v-model="identifier"
      />
    </div>
    <button
      type="button"
      class="button normal-input button-submit separate-bottom"
      :disabled="!identifier || !type"
      @click="emitCreate"
    >
      {{ identifierRecord?.id ? 'Update' : 'Create' }}
    </button>
    <button
      v-if="identifierRecord?.id"
      type="button"
      class="button normal-input button-default separate-bottom margin-small-left"
      @click="emit('cancel')"
    >
      Cancel
    </button>
  </div>
</template>

<script setup>
import { ref } from 'vue'

const props = defineProps({
  type: {
    type: [String, null],
    required: true
  },

  identifierRecord: {
    type: Object,
    default: undefined
  }
})

const emit = defineEmits(['create', 'cancel'])
const identifier = ref(props.identifierRecord?.identifier ?? null)

const emitCreate = () => {
  emit('create', {
    identifier: identifier.value
  })
}
</script>
