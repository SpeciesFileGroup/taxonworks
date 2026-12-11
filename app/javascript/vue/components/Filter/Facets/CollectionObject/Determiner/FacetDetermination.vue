<template>
  <FacetContainer>
    <h3>Determinations</h3>
    <div class="margin-medium-top">
      <label>Otu</label>
      <autocomplete
        url="/otus/autocomplete"
        placeholder="Select an OTU"
        param="term"
        label="label_html"
        clear-after
        display="label"
        @get-item="addOtu($event.id)"
      />
    </div>
    <div class="field">
      <ul class="no_bullets table-entrys-list">
        <li
          class="middle flex-separate list-complete-item"
          v-for="(otu, index) in otus"
          :key="otu.id"
        >
          <span v-html="otu.object_tag" />
          <VBtn
            icon
            variant="tonal"
            color="primary"
            @click="removeOtu(index)"
          >
            <IconTrash class="w-4 h-4" />
          </VBtn>
        </li>
      </ul>
    </div>
    <div class="field margin-small-top">
      <FacetPeople
        class="no-shadow no-padding"
        v-model="params"
        role="Determiner"
        title="Determiner"
        klass="CollectionObject"
        param-people="determiner_id"
        param-all="determiner_id_all"
        :role-type="DETERMINER_SELECTOR"
        toggle
        @toggle="
          ($event) => {
            isCurrentDeterminationVisible = $event
          }
        "
      >
        <template #title>
          <label>Determiner</label>
        </template>
      </FacetPeople>
    </div>

    <FacetCurrentDetermination
      v-if="isCurrentDeterminationVisible"
      v-model="params"
      param-name="current_determinations"
    />
  </FacetContainer>
</template>

<script setup>
import FacetContainer from '@/components/Filter/Facets/FacetContainer.vue'
import Autocomplete from '@/components/ui/Autocomplete'
import FacetPeople from '../../shared/FacetPeople.vue'
import FacetCurrentDetermination from '@/components/Filter/Facets/shared/FacetCurrentDetermination.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import IconTrash from '@/components/Icon/IconTrash.vue'
import { DETERMINER_SELECTOR } from '@/constants/index.js'
import { Otu } from '@/routes/endpoints'
import { ref, computed, watch, onBeforeMount } from 'vue'

const props = defineProps({
  modelValue: {
    type: Object,
    default: () => ({})
  }
})

const emit = defineEmits(['update:modelValue'])

const otus = ref([])
const isCurrentDeterminationVisible = ref(true)

const params = computed({
  get: () => props.modelValue,
  set: (value) => emit('update:modelValue', value)
})

watch(
  otus,
  (newVal) => {
    params.value.otu_id = newVal.map((otu) => otu.id)
  },
  { deep: true }
)

watch(
  () => props.modelValue.otu_id,
  (newVal, oldVal) => {
    if (!newVal?.length && oldVal?.length) {
      otus.value = []
    }
  },
  { deep: true }
)

watch(isCurrentDeterminationVisible, () => {
  params.value.current_determinations = undefined
})

onBeforeMount(() => {
  const { otu_id = [] } = props.modelValue

  otu_id.forEach((id) => {
    addOtu(id)
  })
})

function addOtu(id) {
  Otu.find(id).then((response) => {
    otus.value.push(response.body)
  })
}

function removeOtu(index) {
  otus.value.splice(index, 1)
}
</script>
