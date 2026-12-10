<template>
  <div>
    <VBtn
      color="primary"
      medium
      @click="isModalVisible = true"
    >
      Georeferencers ({{ activeCount }})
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
import { ROLE_GEOREFERENCER } from '@/constants'
import { computed, ref, useTemplateRef } from 'vue'

const roles = defineModel({
  type: Array,
  default: () => []
})

const isModalVisible = ref(false)
const rolePicker = useTemplateRef('rolePicker')

const activeCount = computed(
  () => roles.value.filter((role) => !role._destroy).length
)

function addPerson(person) {
  rolePicker.value.addPerson(person)
}
</script>
