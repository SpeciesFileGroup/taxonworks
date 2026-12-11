<template>
  <div class="flex-col gap-xsmall">
    <VBtn
      color="primary"
      medium
      @click="isModalVisible = true"
    >
      Select ({{ activeCount }})
    </VBtn>
    <VBtn
      color="primary"
      medium
      :disabled="!currentUserPersonId || hasCurrentUser"
      :title="meTitle"
      @click="addCurrentUser"
    >
      Me
    </VBtn>
    <VModal
      v-if="isModalVisible"
      :container-style="{ width: '600px' }"
      @close="isModalVisible = false"
    >
      <template #header>
        <h3>Georeferencers</h3>
      </template>
      <template #body>
        <p>
          Georeferencers are saved along with the georeference when the
          collecting event is saved.
        </p>
        <GeoreferencerSelector @selected="addPerson" />
        <RolePicker
          ref="rolePicker"
          v-model="roles"
          :create-form="false"
          :autofocus="false"
          :role-type="ROLE_GEOREFERENCER"
        />
      </template>
    </VModal>
  </div>
</template>

<script setup>
import GeoreferencerSelector from '@/components/radials/object/components/georeferencers/GeoreferencerSelector.vue'
import RolePicker from '@/components/role_picker.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import VModal from '@/components/ui/Modal.vue'
import { People } from '@/routes/endpoints'
import { ROLE_GEOREFERENCER } from '@/constants'
import { getCurrentUserPersonId } from '@/helpers'
import { computed, ref, useTemplateRef } from 'vue'

const roles = defineModel({
  type: Array,
  default: () => []
})

const currentUserPersonId = getCurrentUserPersonId()
const isModalVisible = ref(false)
const rolePicker = useTemplateRef('rolePicker')

const activeCount = computed(
  () => roles.value.filter((role) => !role._destroy).length
)

const hasCurrentUser = computed(() =>
  roles.value.some(
    (role) => role.person_id === currentUserPersonId && !role._destroy
  )
)

const meTitle = computed(() => {
  if (!currentUserPersonId) {
    return 'Your user account is not linked to a person (set it in your account settings)'
  }

  return hasCurrentUser.value
    ? 'You are already a georeferencer'
    : 'Add yourself as a georeferencer'
})

function addPerson(person) {
  rolePicker.value.addPerson(person)
}

// Same role shape as RolePicker's, so the Select modal shows it.
async function addCurrentUser() {
  const removed = roles.value.find(
    (role) => role.person_id === currentUserPersonId && role._destroy
  )

  if (removed) {
    delete removed._destroy
    return
  }

  const { body: person } = await People.find(currentUserPersonId)

  roles.value = [
    ...roles.value,
    {
      global_id: person.global_id,
      type: ROLE_GEOREFERENCER,
      person_id: person.id,
      cached: person.cached,
      first_name: person.first_name,
      last_name: person.last_name,
      position: roles.value.length + 1
    }
  ]
}
</script>
