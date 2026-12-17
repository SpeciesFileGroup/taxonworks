<template>
  <div>
    <label>OTU</label>
    <div class="horizontal-left-content middle field">
      <SelectedItem
        v-if="store.otu"
        class="full_width"
        label="object_label"
        :item="store.otu"
        @unset="store.otu = undefined"
      />
      <AutoselectPicker
        v-else
        class="full_width"
        model="otus"
        param="otu_id"
        get-object
        preferences-key="otu_for_simple_new_specimen"
        @select="store.otu = $event"
      />
      <VLock
        class="margin-small-left"
        v-model="store.settings.lock.otu"
      />
    </div>
  </div>
</template>

<script setup>
import { useStore } from '../store/useStore'
import { watch } from 'vue'
import AutoselectPicker from '@/components/ui/AutoselectPicker.vue'
import SelectedItem from './SelectedItem.vue'
import VLock from '@/components/ui/VLock/index.vue'

const store = useStore()

watch(
  () => store.settings.lock.otu,
  (newVal) => {
    if (!newVal) {
      store.otu = undefined
    }
  }
)
</script>
