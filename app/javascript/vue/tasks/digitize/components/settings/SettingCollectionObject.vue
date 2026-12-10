<template>
  <VBtn
    icon
    medium
    variant="tonal"
    color="primary"
    title="Layout settings"
    @click="showModal = true"
  >
    <IconSettings class="w-4 h-4" />
  </VBtn>
  <VModal
    v-if="showModal"
    @close="showModal = false"
    :container-style="{ width: '500px' }"
  >
    <template #header>
      <h3>Layout settings</h3>
    </template>
    <template #body>
      <h3>Collection object form</h3>
      <ul class="no_bullets">
        <li
          v-for="(label, key) in LAYOUT_SETTING"
          :key="key"
        >
          <label>
            <input
              :value="preferences[key]"
              :checked="!preferences[key]"
              @click="
                store.dispatch(ActionNames.UpdateLayoutPreferences, {
                  key,
                  value: !preferences[key]
                })
              "
              type="checkbox"
            />
            {{ label }}
          </label>
        </li>
      </ul>
      <h3 class="separate-top">Behavior</h3>
      <label
        v-help.sections.global.reorderFields
        class="middle horizontal-left-content gap-small"
      >
        <input
          type="checkbox"
          v-model="settings.sortable"
        />
        Reorder fields
      </label>
    </template>
  </VModal>
</template>

<script setup>
import { computed, ref } from 'vue'
import { useStore } from 'vuex'
import { GetterNames } from '../../store/getters/getters'
import { MutationNames } from '../../store/mutations/mutations.js'
import { ActionNames } from '../../store/actions/actions'
import {
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_CITATIONS,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_ATTRIBUTES,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_BUFFERED,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_DEPICTIONS,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_PREPARATION,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_REPOSITORY,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_CATALOG_NUMBER,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_RECORD_NUMBER,
  COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_VALIDATIONS
} from '@/tasks/digitize/const/layout'
import VBtn from '@/components/ui/VBtn/index.vue'
import VModal from '@/components/ui/Modal.vue'
import IconSettings from '@/components/Icon/IconSettings.vue'

const LAYOUT_SETTING = {
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_ATTRIBUTES]: 'Data attributes',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_BUFFERED]: 'Buffered',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_CATALOG_NUMBER]: 'Catalog number',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_RECORD_NUMBER]: 'Record number',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_CITATIONS]: 'Citations',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_DEPICTIONS]: 'Depictions',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_PREPARATION]: 'Preparation',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_REPOSITORY]: 'Repository',
  [COMPREHENSIVE_COLLECTION_OBJECT_LAYOUT_VALIDATIONS]: 'Soft validations'
}

const store = useStore()
const preferences = computed(
  () => store.getters[GetterNames.GetPreferences]?.layout || {}
)
const settings = computed({
  get() {
    return store.getters[GetterNames.GetSettings]
  },
  set(value) {
    store.commit(MutationNames.SetSettings, value)
  }
})
const showModal = ref(false)
</script>
