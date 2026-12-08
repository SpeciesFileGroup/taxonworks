<template>
  <fieldset class="fieldset">
    <legend>Name this work, or reload previous</legend>
    <SmartSelectorItem
      v-if="composition"
      :item="composition"
      label="name"
      @unset="emit('unset')"
    />
    <div
      v-else
      class="flex-col gap-small"
    >
      <div class="horizontal-left-content middle gap-small">
        <input
          v-model="name"
          type="text"
          class="full_width"
          placeholder="Name this work"
          @keyup.enter="create"
        />
        <VBtn
          color="create"
          medium
          :disabled="!name.trim()"
          @click="create"
        >
          Create
        </VBtn>
      </div>
      <div class="horizontal-left-content middle gap-small">
        <VAutocomplete
          class="full_width"
          url="/compositions/autocomplete"
          param="term"
          label="label_html"
          placeholder="Search previous..."
          :add-params="{ type: LAYOUT_TASK }"
          clear-after
          @select="({ id }) => emit('select', { id })"
        />
        <ButtonPinned
          section="Compositions"
          type="Composition"
          @get-id="(id) => emit('select', { id })"
        />
        <RecentButton @select="({ id }) => emit('select', { id })" />
      </div>
    </div>
  </fieldset>
</template>

<script setup>
import { ref } from 'vue'
import { LAYOUT_TASK } from '@/constants'
import VAutocomplete from '@/components/ui/Autocomplete.vue'
import ButtonPinned from '@/components/ui/Button/ButtonPinned.vue'
import SmartSelectorItem from '@/components/ui/SmartSelectorItem.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import RecentButton from './RecentButton.vue'

defineProps({
  composition: {
    type: Object,
    default: null
  }
})

const emit = defineEmits(['select', 'create', 'unset'])

const name = ref('')

function create() {
  if (!name.value.trim()) return

  emit('create', name.value.trim())
  name.value = ''
}
</script>
