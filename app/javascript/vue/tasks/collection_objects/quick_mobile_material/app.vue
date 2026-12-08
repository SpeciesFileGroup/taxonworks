<template>
  <div>
    <VSpinner
      v-if="store.isLoading"
      full-screen
      legend="Loading..."
    />
    <TaskTokenBar />

    <div
      class="horizontal-left-content align-start gap-medium flex-wrap-row margin-medium-bottom"
    >
      <CompositionPicker
        :composition="store.composition"
        @select="({ id }) => store.loadComposition(id)"
        @create="(name) => store.createComposition(name)"
        @unset="store.unsetComposition()"
      />
      <SettingsPanel />
      <div class="align-self-center">
        <QrCodeButton />
      </div>
    </div>

    <ItemsTable
      v-if="store.composition"
      :items="store.items"
    />
  </div>
</template>

<script setup>
import { onBeforeMount, watch } from 'vue'
import { setParam } from '@/helpers'
import { useQueryParam } from '@/tasks/data_attributes/field_synchronize/composables'
import { RouteNames } from '@/routes/routes'
import useStore from './store/store'
import VSpinner from '@/components/ui/VSpinner.vue'
import CompositionPicker from './components/CompositionPicker.vue'
import ItemsTable from './components/ItemsTable.vue'
import QrCodeButton from './components/QrCodeButton.vue'
import SettingsPanel from './components/SettingsPanel.vue'
import TaskTokenBar from './components/TaskTokenBar.vue'

const store = useStore()

watch(
  () => store.composition?.id,
  (id) => setParam(RouteNames.QuickMobileMaterial, 'composition_id', id)
)

onBeforeMount(async () => {
  await store.loadSettings()

  const { composition_id: compositionId } = useQueryParam().parameters

  if (compositionId) await store.loadComposition(compositionId).catch(() => {})
})
</script>
