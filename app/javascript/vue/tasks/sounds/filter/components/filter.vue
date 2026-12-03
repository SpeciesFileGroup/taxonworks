<template>
  <FacetSoundName
    v-model="params"
    title="Name"
    param-text="name"
    param-exact="name_exact"
  />
  <FacetOtu
    v-model="params"
    :target="SOUND"
    :includes="['otus', 'collection_objects', 'field_occurrences']"
  />
  <FacetConveyanceObjectType v-model="params" />
  <FacetCollectingEvent v-model="params" />
  <FacetCollectionObject v-model="params" />
  <FacetFieldOccurrence v-model="params" />
  <FacetPeople
    title="Creator"
    :klass="SOUND"
    param-people="creator_id"
    param-all="creator_id_all"
    :role-type="[ROLE_ATTRIBUTION_CREATOR]"
    v-model="params"
  />
  <FacetPeople
    title="Editor"
    :klass="SOUND"
    param-people="editor_id"
    param-all="editor_id_all"
    :role-type="[ROLE_ATTRIBUTION_EDITOR]"
    v-model="params"
  />
  <FacetPeopleOrOrganizations
    title="Owner"
    :klass="SOUND"
    param-people="owner_id"
    param-organization="owner_organization_id"
    param-all="owner_id_all"
    :role-type="[ROLE_ATTRIBUTION_OWNER]"
    v-model="params"
  />
  <FacetPeopleOrOrganizations
    title="Copyright holder"
    :klass="SOUND"
    param-people="copyright_holder_id"
    param-organization="copyright_holder_organization_id"
    param-all="copyright_holder_id_all"
    :role-type="[ROLE_ATTRIBUTION_COPYRIGHT_HOLDER]"
    v-model="params"
  />
  <FacetYears v-model="params" />
  <FacetLicenses v-model="params" />
  <FacetTags
    :target="SOUND"
    v-model="params"
  />
  <FacetNotes v-model="params" />
  <FacetDataAttribute v-model="params" />
  <FacetUsers v-model="params" />
  <FacetWith
    v-for="param in WITH_PARAMS"
    :key="param"
    :title="param"
    :param="param"
    v-model="params"
  />
</template>

<script setup>
import { computed } from 'vue'
import {
  ROLE_ATTRIBUTION_COPYRIGHT_HOLDER,
  ROLE_ATTRIBUTION_CREATOR,
  ROLE_ATTRIBUTION_EDITOR,
  ROLE_ATTRIBUTION_OWNER,
  SOUND
} from '@/constants'
import FacetFieldOccurrence from '@/components/Filter/Facets/FieldOccurrence/FacetFieldOccurrence.vue'
import FacetCollectionObject from '@/components/Filter/Facets/CollectionObject/FacetCollectionObject.vue'
import FacetUsers from '@/components/Filter/Facets/shared/FacetHousekeeping/FacetHousekeeping.vue'
import FacetTags from '@/components/Filter/Facets/shared/FacetTags.vue'
import FacetOtu from '@/components/Filter/Facets/Otu/FacetOtu.vue'
import FacetWith from '@/components/Filter/Facets/shared/FacetWith.vue'
import FacetSoundName from '@/components/Filter/Facets/shared/FacetText.vue'
import FacetConveyanceObjectType from '@/components/Filter/Facets/Conveyance/FacetConveyanceObjectType.vue'
import FacetCollectingEvent from '@/tasks/biological_associations/filter/components/Facet/FacetCollectingEvent.vue'
import FacetDataAttribute from '@/components/Filter/Facets/shared/FacetDataAttribute/FacetDataAttribute.vue'
import FacetNotes from '@/components/Filter/Facets/shared/FacetNotes.vue'
import FacetPeople from '@/components/Filter/Facets/shared/FacetPeople.vue'
import FacetPeopleOrOrganizations from '@/components/Filter/Facets/shared/FacetPeopleOrOrganizations.vue'
import FacetLicenses from '@/components/Filter/Facets/shared/FacetLicenses.vue'
import FacetYears from '@/components/Filter/Facets/shared/FacetYears.vue'

const props = defineProps({
  modelValue: {
    type: Object,
    default: () => ({})
  }
})

const WITH_PARAMS = [
  'attribution',
  'citations',
  'notes',
  'conveyances',
  'with_name'
]

const emit = defineEmits(['update:modelValue'])

const params = computed({
  get: () => props.modelValue,
  set: (value) => emit('update:modelValue', value)
})
</script>
