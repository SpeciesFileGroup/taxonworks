<template>
  <div class="identifier_annotator">
    <div v-if="editingIdentifier">
      <p class="capitalize">Type: {{ editingTypeLabel }}</p>
      <IdentifierLocal
        v-if="editingIdentifier.namespace_id"
        :key="editingIdentifier.id"
        :type="editingIdentifier.type"
        :object-type="objectType"
        :identifier-record="editingIdentifier"
        @create="saveIdentifier"
        @cancel="editingIdentifier = null"
      />
      <IdentifierForm
        v-else
        :key="editingIdentifier.id"
        :type="editingIdentifier.type"
        :identifier-record="editingIdentifier"
        @create="saveIdentifier"
        @cancel="editingIdentifier = null"
      />
    </div>
    <IdentifierList
      v-else
      :list="typeList"
      v-model="listSelected"
    />
    <div v-if="listSelected && !editingIdentifier">
      <IdentifierType
        v-model="typeIdentifier"
        :list="listSelected"
        :types="typeList[listSelected]"
      />

      <div
        v-if="isSharedGlobal"
        class="feedback feedback-warning feedback-thin margin-small-top margin-small-bottom"
      >
        Global identifiers are shared with all projects: anything added,
        edited or deleted here is seen by every project. Local identifiers
        belong only to this project.
      </div>

      <IdentifierLocal
        v-if="isLocal"
        :type="typeIdentifier"
        :object-type="objectType"
        @create="saveIdentifier"
      />
      <IdentifierForm
        v-else
        :type="typeIdentifier"
        @create="saveIdentifier"
      />
    </div>
    <IdentifierTable
      v-model="list"
      :editable-types="creatableTypes"
      @edit="(item) => (editingIdentifier = item)"
      @delete="removeItem"
    />
  </div>
</template>
<script setup>
import IdentifierList from './identifierList.vue'
import IdentifierType from './IdentifierType.vue'
import IdentifierLocal from './IdentifierLocal.vue'
import IdentifierForm from './IdentifierForm.vue'
import IdentifierTable from './IdentifierTable.vue'
import { useSlice } from '@/components/radials/composables'
import { Identifier } from '@/routes/endpoints'
import { computed, ref, watch } from 'vue'
import { IDENTIFIER_UNKNOWN } from '@/constants'

const props = defineProps({
  objectId: {
    type: Number,
    required: true
  },

  objectType: {
    type: String,
    required: true
  },

  radialEmit: {
    type: Object,
    required: true
  },

  metadata: {
    type: Object,
    default: () => ({})
  }
})

const isLocal = computed(() => listSelected.value === 'local')
const isSharedGlobal = computed(
  () =>
    listSelected.value === 'global' &&
    props.metadata?.endpoints?.identifiers?.scope === 'mixed'
)
const typeList = ref([])
const listSelected = ref()
const typeIdentifier = ref(null)
const editingIdentifier = ref(null)
const creatableTypes = computed(() =>
  Object.values(typeList.value).flatMap((group) => Object.keys(group.all))
)
const editingTypeLabel = computed(() => {
  const type = editingIdentifier.value?.type

  for (const group of Object.values(typeList.value)) {
    if (group.all?.[type]) {
      return group.all[type].label
    }
  }

  return type
})
const { list, addToList, removeFromList } = useSlice({
  radialEmit: props.radialEmit
})

Identifier.types().then(({ body }) => {
  const list = body
  const keys = Object.keys(body)

  keys.forEach((key) => {
    const itemList = list[key]
    itemList.common = Object.fromEntries(
      itemList.common.map((item) => [
        item,
        Object.entries(itemList.all).find(([key]) => key === item)[1]
      ])
    )
  })

  typeList.value = body
})

watch(listSelected, (newVal) => {
  typeIdentifier.value = newVal === 'unknown' ? IDENTIFIER_UNKNOWN : null
})

function saveIdentifier(params) {
  if (editingIdentifier.value) {
    updateIdentifier(params)
  } else {
    createIdentifier(params)
  }
}

function createIdentifier(params) {
  const identifier = {
    ...params,
    type: typeIdentifier.value,
    identifier_object_id: props.objectId,
    identifier_object_type: props.objectType
  }

  Identifier.create({ identifier })
    .then(({ body }) => {
      addToList(body, { prepend: true })
      listSelected.value = undefined
    })
    .catch(() => {})
}

function updateIdentifier(params) {
  Identifier.update(editingIdentifier.value.id, { identifier: params })
    .then(({ body }) => {
      addToList(body)
      editingIdentifier.value = null
    })
    .catch(() => {})
}

function removeItem(item) {
  Identifier.destroy(item.id).then(() => {
    if (editingIdentifier.value?.id === item.id) {
      editingIdentifier.value = null
    }

    removeFromList(item)
  })
}

Identifier.where({
  identifier_object_id: props.objectId,
  identifier_object_type: props.objectType,
  per: 500
}).then(({ body }) => {
  list.value = body
})
</script>
