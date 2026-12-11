<template>
  <SmartSelector
    model="people"
    :target="ROLE_GEOREFERENCER"
    :klass="GEOREFERENCE"
    label="cached"
    :params="{ role_type: ROLE_GEOREFERENCER }"
    :autocomplete-params="{
      roles: [ROLE_GEOREFERENCER]
    }"
    :autocomplete="false"
    @selected="emit('selected', $event)"
  >
    <template #header>
      <RolePicker
        v-model="pickedRoles"
        :autofocus="false"
        filter-by-role
        hidden-list
        :role-type="ROLE_GEOREFERENCER"
        @create="selectFromPicker"
      />
    </template>
  </SmartSelector>
</template>

<script setup>
import RolePicker from '@/components/role_picker.vue'
import SmartSelector from '@/components/ui/SmartSelector.vue'
import { GEOREFERENCE, ROLE_GEOREFERENCER } from '@/constants'
import { nextTick, ref } from 'vue'

const emit = defineEmits(['selected'])

// Scratch list for the picker's autocomplete/new-person form; emptied after
// each pick so re-picking a removed person still emits. RolePicker emits
// `create` before writing its own list back to the model, so empty it on the
// next tick, after that write.
const pickedRoles = ref([])

function selectFromPicker(role) {
  nextTick(() => {
    pickedRoles.value = []
  })
  emit('selected', {
    id: role.person_id,
    global_id: role.global_id,
    cached: role.cached,
    first_name: role.first_name,
    last_name: role.last_name
  })
}
</script>
