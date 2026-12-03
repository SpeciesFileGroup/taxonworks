<template>
  <FacetContainer>
    <h3>
      Matching identifiers
      <template v-if="identifiersCount"> ({{ identifiersCount }}) </template>
    </h3>
    <div class="label-above">
      <textarea
        v-tabkey
        v-model="matchIdentifiers"
        class="full_width"
        placeholder="Paste or type identifiers..."
        :rows="rows"
      />
    </div>
    <div class="field">
      <label>
        <input
          type="checkbox"
          v-model="matchCase"
        />
        Match case
      </label>
    </div>
    <div class="field">
      <ul class="no_bullets">
        <li
          v-for="item in MATCH_OPTIONS"
          :key="item.label"
        >
          <label>
            <input
              type="radio"
              :value="item.value"
              :disabled="type !== TYPE_PARAMETERS.Identifier"
              v-model="isPartial"
            />
            {{ item.label }}
          </label>
        </li>
      </ul>
    </div>

    <div class="field label-above">
      <label><b>Delimiter</b></label>
      <span class="display-block">
        <i>Use </i>\n<i> for newlines, </i>\t<i> for tabs.</i>
      </span>
      <input
        v-model="delimiterIdentifier"
        type="text"
        class="full_width"
      />
    </div>

    <div class="field">
      <b>Type</b>
      <ul class="no_bullets">
        <li
          v-for="(value, key) in TYPE_PARAMETERS"
          :key="key"
        >
          <label :data-help="TYPE_HELP[value]">
            <input
              type="radio"
              :value="value"
              v-model="type"
            />
            {{ key }}
          </label>
        </li>
      </ul>
    </div>
    <div class="field">
      <label>
        <input
          type="checkbox"
          :value="SORT_BY_VALUE"
          v-model="sortBy"
        />
        Sort as listed
      </label>
    </div>
    <VModal
      v-if="isModalVisible"
      @close="() => (isModalVisible = false)"
      :container-style="{
        width: '80vw'
      }"
    >
      <template #header>
        <h3>
          Matching identifiers
          <template v-if="identifiersCount">
            ({{ identifiersCount }})
          </template>
        </h3>
      </template>
      <template #body>
        <div class="label-above">
          <textarea
            v-tabkey
            class="full_width"
            v-model="matchIdentifiers"
            placeholder="Paste or type identifiers..."
            rows="30"
          />
        </div>
        <div class="field">
          <label>
            <input
              type="checkbox"
              v-model="matchCase"
            />
            Match case
          </label>
        </div>
        <div class="field">
          <ul class="no_bullets">
            <li
              v-for="item in MATCH_OPTIONS"
              :key="item.label"
            >
              <label>
                <input
                  type="radio"
                  :value="item.value"
                  :disabled="type !== TYPE_PARAMETERS.Identifier"
                  v-model="isPartial"
                />
                {{ item.label }}
              </label>
            </li>
          </ul>
        </div>

        <div class="field label-above">
          <label><b>Delimiter</b></label>
          <span class="display-block">
            <i>Use </i>\n<i> for newlines, </i>\t<i> for tabs.</i>
          </span>
          <input
            v-model="delimiterIdentifier"
            type="text"
            class="full_width"
          />
        </div>

        <div class="field">
          <b>Type</b>
          <ul class="no_bullets">
            <li
              v-for="(value, key) in TYPE_PARAMETERS"
              :key="key"
            >
              <label :data-help="TYPE_HELP[value]">
                <input
                  type="radio"
                  :value="value"
                  v-model="type"
                />
                {{ key }}
              </label>
            </li>
          </ul>
        </div>
        <div class="field">
          <label>
            <input
              type="checkbox"
              v-model="sortBy"
            />
            Sort as listed
          </label>
        </div>
      </template>
    </VModal>
  </FacetContainer>
</template>

<script setup>
import { computed, ref, onBeforeMount, watch } from 'vue'
import { useHotkey } from '@/composables'
import { vTabkey } from '@/directives'
import { getPlatformKey } from '@/helpers'
import FacetContainer from '@/components/Filter/Facets/FacetContainer.vue'
import VModal from '@/components/ui/Modal.vue'

const SORT_BY_VALUE = 'match_identifiers'
const SPECIAL_CHAR = {
  '\n': '\\n',
  '\t': '\\t'
}

const TYPE_PARAMETERS = {
  Internal: 'internal',
  Identifier: 'identifier'
}

const MATCH_OPTIONS = [
  {
    label: 'Exact',
    value: false
  },
  {
    label: 'Partial',
    value: true
  }
]

const TYPE_HELP = {
  internal: 'Internal identifiers are TaxonWorks record IDs, e.g. collecting_events.id values like 123.',
  identifier: undefined
}

const props = defineProps({
  modelValue: {
    type: Object,
    default: () => ({})
  },

  rows: {
    type: Number,
    default: 5
  }
})

const emit = defineEmits(['update:modelValue'])

const type = ref()
const delimiter = ref()
const isPartial = ref(false)
// The server ignores case unless match_identifiers_caseless is false
const matchCase = ref(false)
const isSortedByMatch = ref(true)
const isModalVisible = ref(false)
const shortcuts = ref([
  {
    keys: [getPlatformKey(), 'Shift', 'M'],
    handler() {
      isModalVisible.value = true
    }
  }
])

useHotkey(shortcuts.value)

const identifiersCount = computed(
  () =>
    delimiter.value &&
    matchIdentifiers.value?.split(
      delimiter.value.replace(/\\n/g, '\n').replace(/\\t/g, '\t')
    ).length
)

// Partial only applies to identifier matching
function partialParam() {
  return (isPartial.value && type.value === TYPE_PARAMETERS.Identifier) || undefined
}

const params = computed({
  get: () => props.modelValue,
  set: (value) => emit('update:modelValue', value)
})

const sortBy = computed({
  get: () => isSortedByMatch.value,
  set: (value) => {
    isSortedByMatch.value = value

    if (!matchIdentifiers.value || !value) {
      params.value.order_by = undefined
    } else {
      params.value.order_by = SORT_BY_VALUE
    }
  }
})

const matchIdentifiers = computed({
  get: () => props.modelValue.match_identifiers,
  set: (value) => {
    if (value) {
      Object.assign(params.value, {
        match_identifiers: value,
        match_identifiers_type: type.value,
        match_identifiers_delimiter: delimiter.value
          .replace(/\\n/g, '\n')
          .replace(/\\t/g, '\t'),
        match_identifiers_partial: partialParam(),
        match_identifiers_caseless: matchCase.value ? false : undefined,
        order_by: isSortedByMatch.value ? SORT_BY_VALUE : undefined
      })
    } else {
      Object.assign(params.value, {
        match_identifiers: undefined,
        match_identifiers_type: undefined,
        match_identifiers_delimiter: undefined,
        match_identifiers_partial: undefined,
        match_identifiers_caseless: undefined,
        order_by: undefined
      })
    }
  }
})

const delimiterIdentifier = computed({
  get: () => delimiter.value,
  set: (value) => {
    delimiter.value = value

    if (!matchIdentifiers.value) {
      params.value.match_identifiers_delimiter = undefined
    } else {
      params.value.match_identifiers_delimiter = value
    }
  }
})

watch(type, (newVal) => {
  if (matchIdentifiers.value) {
    params.value.match_identifiers_type = newVal
  } else {
    params.value.match_identifiers_type = undefined
  }
})

watch([isPartial, type], () => {
  params.value.match_identifiers_partial = matchIdentifiers.value
    ? partialParam()
    : undefined
})

watch(matchCase, (newVal) => {
  params.value.match_identifiers_caseless =
    matchIdentifiers.value && newVal ? false : undefined
})

onBeforeMount(() => {
  const delimiterValue = params.value.match_identifiers_delimiter

  type.value = params.value.match_identifiers_type || TYPE_PARAMETERS.Identifier
  delimiter.value = SPECIAL_CHAR[delimiterValue] || delimiterValue || '\\n'
  // Booleans restored from the URL arrive as strings
  isPartial.value = String(params.value.match_identifiers_partial) === 'true'
  matchCase.value = String(params.value.match_identifiers_caseless) === 'false'
})

TW.workbench.keyboard.createLegend(
  `${getPlatformKey()}+shift+m`,
  'Open match identifiers facet in full screen mode',
  'Filter task'
)
</script>
