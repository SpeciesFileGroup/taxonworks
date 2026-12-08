<template>
  <li
    v-if="Object.keys(taxonomy).length"
    class="tree-descendants-item"
  >
    <DescendantsExpand
      v-if="!taxonomy.leaf_node"
      v-model="isTreeVisible"
    />
    <a
      :href="`${RouteNames.BrowseOtu}?otu_id=${taxonomy.otu_id}`"
      v-html="taxonomy.name"
    />
    <ul
      v-if="taxonomy.nomenclatural_synonyms?.length"
      class="tree-synonyms"
    >
      <li
        v-for="(synonym, index) in taxonomy.nomenclatural_synonyms"
        :key="synonym"
      >
        <span class="tree-synonyms-marker">=</span>
        <a
          v-if="taxonomy.nomenclatural_synonyms_otu_id?.[index]"
          :href="`${RouteNames.BrowseOtu}?otu_id=${taxonomy.nomenclatural_synonyms_otu_id[index]}`"
          v-html="synonym"
        />
        <span
          v-else
          v-html="synonym"
        />
      </li>
    </ul>

    <ul
      v-if="descendants.length"
      class="tree-descendants"
    >
      <template
        v-for="item in descendants"
        :key="item.otu_id"
      >
        <DescendantsTree
          v-if="isTreeVisible"
          :taxonomy="item"
        />
      </template>
    </ul>
  </li>
</template>

<script setup>
import DescendantsTree from './PanelDescendantsTree.vue'
import DescendantsExpand from './PanelDescendantsExpand.vue'
import { Otu } from '@/routes/endpoints'
import { ref, watch } from 'vue'
import { RouteNames } from '@/routes/routes'

const props = defineProps({
  taxonomy: {
    type: Object,
    required: true
  },

  level: {
    type: Number,
    default: 1
  }
})

const isTreeVisible = ref(!!props.taxonomy.descendants.length)
const descendants = ref([...props.taxonomy.descendants])

watch(isTreeVisible, (newVal) => {
  if (newVal) {
    loadDescendants()
  }
})

function loadDescendants() {
  if (descendants.value.length) {
    return
  }
  Otu.taxonomy(props.taxonomy.otu_id, {
    max_descendants_depth: 1
  }).then(({ body }) => {
    descendants.value = body.descendants
  })
}
</script>

<style lang="scss" scoped>
.tree-descendants {
  list-style: none;
  margin: 0;
  margin-left: 14px;
  padding: 0;
}

.tree-descendants-item {
  position: relative;
  margin: 0;
  padding: 0px 6px;
  border-left: 1px solid var(--border-color);
}

.tree-descendants-item:last-child {
  border-left: none;
}

.tree-descendants-item:before {
  position: relative;
  top: -0.3em;
  height: 1em;
  width: var(--spacing-sm);
  border-bottom: 1px solid var(--border-color);
  content: '';
  display: inline-block;
  left: -6px;
}

.tree-descendants-item:last-child:before {
  border-left: 1px solid var(--border-color);
}

.tree-synonyms {
  list-style: none;
  margin: 0;
  padding: 0 0 var(--spacing-md) var(--spacing-sm);

  .tree-synonyms-marker {
    margin-right: var(--spacing-xxs);
    color: var(--taxon-name-invalid-color);
  }
}
</style>
