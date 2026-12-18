<template>
  <PanelLayout
    :spinner="isLoading"
    :empty="!hasContent"
    :status="status"
    :title="title"
  >
    <ul
      v-if="hasContent"
      class="tree-descendants-root"
    >
      <DescendantsTree :taxonomy="taxonomy" />
    </ul>
    <div v-else>No descendants or synonyms available</div>
  </PanelLayout>
</template>

<script setup>
import PanelLayout from '../PanelLayout.vue'
import DescendantsTree from './PanelDescendantsTree.vue'
import { computed, ref, watch } from 'vue'
import { Otu } from '@/routes/endpoints'

const props = defineProps({
  status: {
    type: String,
    default: 'unknown'
  },

  title: {
    type: String,
    default: undefined
  },

  otu: {
    type: Object,
    required: true
  }
})

const taxonomy = ref(null)
const isLoading = ref(false)

const hasContent = computed(
  () =>
    !!taxonomy.value?.descendants?.length ||
    !!taxonomy.value?.nomenclatural_synonyms?.length
)

watch(
  () => props.otu?.id,
  async (otuId) => {
    if (!otuId) {
      return
    }

    isLoading.value = true
    Otu.taxonomy(otuId, {
      max_descendants_depth: 1
    })
      .then(({ body }) => {
        taxonomy.value = body
      })
      .finally(() => (isLoading.value = false))
  },
  { immediate: true }
)
</script>

<style scoped>
.tree-descendants-root {
  list-style: none;
  margin: 0;
  margin-left: var(--spacing-xs);
  padding: 0;
}
</style>
