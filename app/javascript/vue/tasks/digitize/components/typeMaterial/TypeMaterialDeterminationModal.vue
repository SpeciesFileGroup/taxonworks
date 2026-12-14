<template>
  <VModal @close="emit('close')">
    <template #header>
      <h3>Add taxon determination</h3>
    </template>
    <template #body>
      <VSpinner v-if="isLoading" />
      <p>
        This collection object has no taxon determination. Do you want to add
        one for <span v-html="taxonName.object_tag" />?
      </p>
      <template v-if="!isLoading">
        <p v-if="!otus.length">
          This taxon name has no OTU. A new OTU will be created for it.
        </p>
        <template v-else>
          <p v-if="otus.length > 1">Select the OTU to use:</p>
          <ul class="no_bullets">
            <li
              v-for="otu in otus"
              :key="otu.id"
            >
              <label>
                <input
                  type="radio"
                  :value="otu.id"
                  v-model="selectedOtuId"
                />
                <span v-html="otu.object_tag" />
              </label>
            </li>
          </ul>
        </template>
      </template>
    </template>
    <template #footer>
      <div class="horizontal-right-content gap-small">
        <VBtn
          v-if="!otus.length"
          color="create"
          medium
          :disabled="isLoading"
          @click="createOtuAndAddDetermination"
        >
          Create OTU and add determination
        </VBtn>
        <VBtn
          v-else
          color="primary"
          medium
          :disabled="isLoading || !selectedOtuId"
          @click="addSelectedOtuDetermination"
        >
          Add determination
        </VBtn>
        <VBtn
          color="primary"
          medium
          @click="emit('close')"
        >
          Skip
        </VBtn>
      </div>
    </template>
  </VModal>
</template>

<script setup>
import { ref } from 'vue'
import { Otu } from '@/routes/endpoints'
import { randomUUID } from '@/helpers'
import { useTaxonDeterminationStore } from '../../store/pinia'
import VModal from '@/components/ui/Modal.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import VSpinner from '@/components/ui/VSpinner.vue'

const props = defineProps({
  taxonName: {
    type: Object,
    required: true
  }
})

const emit = defineEmits(['close'])

const determinationStore = useTaxonDeterminationStore()
const otus = ref([])
const selectedOtuId = ref()
const isLoading = ref(true)

function addDetermination(otu) {
  determinationStore.add({
    uuid: randomUUID(),
    object_tag: otu.object_tag,
    otu_id: otu.id,
    roles_attributes: [],
    isUnsaved: true
  })

  emit('close')
}

function addSelectedOtuDetermination() {
  addDetermination(otus.value.find((otu) => otu.id === selectedOtuId.value))
}

function createOtuAndAddDetermination() {
  isLoading.value = true

  Otu.create({ otu: { taxon_name_id: props.taxonName.id } })
    .then(({ body }) => addDetermination(body))
    .catch(() => {})
    .finally(() => {
      isLoading.value = false
    })
}

Otu.where({ taxon_name_id: [props.taxonName.id] })
  .then(({ body }) => {
    otus.value = body

    if (body.length === 1) {
      selectedOtuId.value = body[0].id
    }
  })
  .catch(() => {})
  .finally(() => {
    isLoading.value = false
  })
</script>
