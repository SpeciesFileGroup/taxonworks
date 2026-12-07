<template>
  <VBtn
    color="primary"
    medium
    :disabled="!isDataCompleted"
    @click="addTypeMaterial"
  >
    {{ typeMaterial.id ? 'Update' : 'Add' }}
  </VBtn>
  <TypeMaterialDeterminationModal
    v-if="determinationTaxonName"
    :taxon-name="determinationTaxonName"
    @close="determinationTaxonName = null"
  />
</template>

<script setup>
import { computed, ref } from 'vue'
import { useStore } from 'vuex'
import { ActionNames } from '../../store/actions/actions'
import { GetterNames } from '../../store/getters/getters'
import { useTaxonDeterminationStore } from '../../store/pinia'
import VBtn from '@/components/ui/VBtn/index.vue'
import TypeMaterialDeterminationModal from './TypeMaterialDeterminationModal.vue'

const store = useStore()
const determinationStore = useTaxonDeterminationStore()
const determinationTaxonName = ref(null)
const typeMaterial = computed(() => store.getters[GetterNames.GetTypeMaterial])
const isDataCompleted = computed(
  () => typeMaterial.value.protonymId && typeMaterial.value.type
)

function addTypeMaterial() {
  const { id, taxon } = typeMaterial.value
  const shouldOfferDetermination =
    !id && taxon && !determinationStore.determinations.length

  store.dispatch(ActionNames.AddTypeSpecimen)

  if (shouldOfferDetermination) {
    determinationTaxonName.value = taxon
  }
}
</script>
