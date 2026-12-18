<template>
  <div>
    <!-- wrapped so the slice's flex column doesn't stretch the disabled button's tooltip target -->
    <div class="margin-small-bottom">
      <MeButton
        medium
        :added="hasCurrentUser"
        @add="createRole"
      />
    </div>
    <GeoreferencerSelector @selected="createRole($event.id)" />
    <TableList
      :list="sortedList"
      :header="['Person', '']"
      :attributes="['object_tag']"
      @delete="removeRole"
    />
  </div>
</template>

<script setup>
import GeoreferencerSelector from './GeoreferencerSelector.vue'
import TableList from '@/components/table_list.vue'
import MeButton from './MeButton.vue'
import { useSlice } from '@/components/radials/composables'
import { Role } from '@/routes/endpoints'
import { ROLE_GEOREFERENCER } from '@/constants'
import { sortArray } from '@/helpers/arrays'
import { getCurrentUserPersonId } from '@/helpers'
import { computed } from 'vue'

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
  }
})

const { list, addToList, removeFromList } = useSlice({
  radialEmit: props.radialEmit
})

const currentUserPersonId = getCurrentUserPersonId()

const sortedList = computed(() => sortArray(list.value, 'position'))

const hasCurrentUser = computed(() => hasPerson(currentUserPersonId))

function hasPerson(personId) {
  return list.value.some((role) => role.person_id === personId)
}

// Like RolePicker, picking someone already listed is a no-op.
function createRole(personId) {
  if (hasPerson(personId)) return

  const role = {
    type: ROLE_GEOREFERENCER,
    person_id: personId,
    role_object_id: props.objectId,
    role_object_type: props.objectType
  }

  Role.create({ role })
    .then(({ body }) => {
      addToList(body)
    })
    .catch(() => {})
}

function removeRole(role) {
  Role.destroy(role.id)
    .then(() => {
      removeFromList(role)
    })
    .catch(() => {})
}

Role.where({
  role_type: [ROLE_GEOREFERENCER],
  role_object_id: props.objectId,
  role_object_type: props.objectType
})
  .then(({ body }) => {
    list.value = body
  })
  .catch(() => {})
</script>
