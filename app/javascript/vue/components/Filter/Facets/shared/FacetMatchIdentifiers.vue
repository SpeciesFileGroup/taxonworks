<template>
  <FacetContainer>
    <h3 :data-help="FACET_HELP">
      Matching identifiers
      <template v-if="identifiersCount"> ({{ identifiersCount }}) </template>
    </h3>
    <!-- One set of fields, moved into the modal while it is open -->
    <Teleport
      :to="modalBody"
      :disabled="!modalBody"
    >
      <div class="label-above">
        <textarea
          v-tabkey
          v-model="matchIdentifiers"
          class="full_width"
          placeholder="Paste or type identifiers..."
          :rows="modalBody ? 30 : rows"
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
      <div
        v-if="allowPartial"
        class="field"
      >
        <ul class="no_bullets">
          <li
            v-for="item in MATCH_OPTIONS"
            :key="item.label"
          >
            <label :data-help="item.help">
              <input
                type="radio"
                :value="item.value"
                :disabled="type !== TYPE_PARAMETERS.Identifier"
                v-model="isPartial"
              />
              {{ item.label }}
            </label>
            <VIcon
              v-if="item.value && partialParam() && partialIgnored.length"
              color="attention"
              name="attention"
              small
              class="separate-left"
              v-tooltip="partialIgnoredMessage"
            />
          </li>
        </ul>
      </div>

      <div class="field label-above">
        <label data-help="The character that separates values in the list."><b>Delimiter</b></label>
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
        <label data-help="Order results by the position in the list of the first value each record matches.">
          <input
            type="checkbox"
            v-model="sortBy"
          />
          Sort as listed
        </label>
      </div>
    </Teleport>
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
        <div ref="modalBody" />
      </template>
    </VModal>
  </FacetContainer>
</template>

<script setup>
import { computed, ref, useTemplateRef, onBeforeMount, watch } from 'vue'
import { useHotkey } from '@/composables'
import { vTabkey, vTooltip } from '@/directives'
import { getPlatformKey } from '@/helpers'
import FacetContainer from '@/components/Filter/Facets/FacetContainer.vue'
import VModal from '@/components/ui/Modal.vue'
import VIcon from '@/components/ui/VIcon/index.vue'

const SORT_BY_VALUE = 'match_identifiers'
// As the server's MATCH_IDENTIFIERS_PARTIAL_MINIMUM: partial matching
// ignores values without 3 letters or digits in a row, or 2 next to a
// separator, e.g. '12', 'a-1', '%'. Ruby's `[[:alnum:]]` is Alphabetic or
// decimal digit; `\p{N}` would also count e.g. '²' and '½', which the
// server doesn't.
const ALNUM = '[\\p{Alphabetic}\\p{Nd}]'
const NOT_ALNUM = '[^\\p{Alphabetic}\\p{Nd}]'
const PARTIAL_MINIMUM = new RegExp(
  `${ALNUM}{3}|${ALNUM}{2}${NOT_ALNUM}|${NOT_ALNUM}${ALNUM}{2}`,
  'u'
)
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
    value: true,
    help: "A value matches any identifier containing it, e.g. '1234' matches 'INHS 1234' and 'INHS 12345'. UUIDs are not partially matched. Values without 3 letters or digits in a row, or 2 next to a space or punctuation, are ignored."
  }
]

const TYPE_HELP = {
  internal: 'TaxonWorks record IDs, e.g. 123.',
  identifier: "Identifiers as displayed, e.g. 'INHS 1234'."
}

const FACET_HELP =
  'Records with an identifier matching any value in the list. Blank lines are ignored. Collection objects and extracts also match through the identifiers of containers holding them.'

const props = defineProps({
  modelValue: {
    type: Object,
    default: () => ({})
  },

  rows: {
    type: Number,
    default: 5
  },

  // Whether to offer the Exact/Partial choice; when false matching is
  // always exact.
  allowPartial: {
    type: Boolean,
    default: true
  }
})

const emit = defineEmits(['update:modelValue'])

const type = ref()
const delimiter = ref()
const isPartial = ref(false)
// The 'Match case' checkbox
const matchCase = ref(false)
const isSortedByMatch = ref(true)
const isModalVisible = ref(false)
// Set once the modal has rendered its body, the Teleport target
const modalBody = useTemplateRef('modalBody')
const shortcuts = ref([
  {
    keys: [getPlatformKey(), 'Shift', 'M'],
    handler() {
      isModalVisible.value = true
    }
  }
])

useHotkey(shortcuts.value)

// The non-blank values in the list
const listEntries = computed(() =>
  delimiter.value && matchIdentifiers.value
    ? matchIdentifiers.value
        .split(delimiter.value.replace(/\\n/g, '\n').replace(/\\t/g, '\t'))
        .map((i) => i.trim())
        .filter(Boolean)
    : []
)

const identifiersCount = computed(() => listEntries.value.length)

const partialIgnored = computed(() =>
  listEntries.value.filter((i) => !PARTIAL_MINIMUM.test(i))
)

const partialIgnoredMessage = computed(() => {
  const ignored = partialIgnored.value
  const shown = ignored.slice(0, 5).map((i) => `'${i}'`).join(', ')
  const more = ignored.length > 5 ? `, and ${ignored.length - 5} more` : ''

  return `Partial matching ignores values without 3 letters or digits in a row, or 2 next to a space or punctuation (${ignored.length}): ${shown}${more}`
})

// The server parameter is the opposite of the checkbox, and ignores case
// when absent: 'Match case' checked sends `match_identifiers_caseless:
// false`, unchecked sends nothing.
function caselessParam() {
  return matchCase.value ? false : undefined
}

// Partial only applies to identifier matching
function partialParam() {
  return (
    (props.allowPartial &&
      isPartial.value &&
      type.value === TYPE_PARAMETERS.Identifier) ||
    undefined
  )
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
        match_identifiers_caseless: caselessParam(),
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

watch(matchCase, () => {
  params.value.match_identifiers_caseless = matchIdentifiers.value
    ? caselessParam()
    : undefined
})

// Sets the options from the params: on load (e.g. from the URL), and when
// the filter replaces the params object, as its Reset does. Clearing the
// list doesn't replace it, so the options are kept then.
function setOptionsFromParams() {
  const delimiterValue = params.value.match_identifiers_delimiter

  type.value = params.value.match_identifiers_type || TYPE_PARAMETERS.Identifier
  delimiter.value = SPECIAL_CHAR[delimiterValue] || delimiterValue || '\\n'
  // Booleans restored from the URL arrive as strings
  isPartial.value = String(params.value.match_identifiers_partial) === 'true'
  // Checked only when the URL had `match_identifiers_caseless=false`
  matchCase.value = String(params.value.match_identifiers_caseless) === 'false'
  isSortedByMatch.value =
    !params.value.match_identifiers ||
    params.value.order_by === SORT_BY_VALUE
}

watch(() => props.modelValue, setOptionsFromParams)

onBeforeMount(setOptionsFromParams)

TW.workbench.keyboard.createLegend(
  `${getPlatformKey()}+shift+m`,
  'Open match identifiers facet in full screen mode',
  'Filter task'
)
</script>
