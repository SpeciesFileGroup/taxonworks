<template>
  <template
    v-for="entry in entries"
    :key="entry.candidate?.source.id ?? 'none'"
  >
    <label
      v-if="!entry.candidate"
      class="candidate"
    >
      <input
        type="radio"
        :name="`candidate-${row.index}`"
        :checked="isNoneChecked"
        title="None of these Sources is the row's"
        @click="emit('select-none', { index: row.index })"
      />
      <span>None of these</span>
    </label>
    <div
      v-else
      :class="[
        'candidate',
        { 'candidate-failing': !evaluation.evaluations[entry.i].passes }
      ]"
    >
      <input
        type="radio"
        :name="`candidate-${row.index}`"
        :checked="exportedSourceId === entry.candidate.source.id"
        title="Select this Source for the row"
        @click="
          emit('select-candidate', {
            index: row.index,
            candidate: entry.candidate
          })
        "
      />
      <a
        :href="sourceUrl(entry.candidate.source.id)"
        target="_blank"
        v-html="entry.candidate.source.object_label"
      />
      <div class="candidate-checks">
        <VBadge
          v-if="isAutomaticPick(evaluation, entry.candidate)"
          class="line-nowrap"
          :color="STATUS_BADGE_COLORS[evaluation.status]"
          :title="
            evaluation.status === STATUS.MATCHED
              ? 'The automatic match; select it to keep it whatever the options'
              : 'The best of the candidates that pass; select one to resolve the row'
          "
        >
          {{ evaluation.status === STATUS.MATCHED ? 'Match' : 'Best guess' }}
        </VBadge>
        <VBadge
          v-if="!isInProject(sourceOf(entry.candidate), projectChanges)"
          class="line-nowrap"
          color="default"
        >
          {{ NOT_IN_PROJECT_LABEL }}
        </VBadge>
        <CheckChips :evaluation="evaluation.evaluations[entry.i]" />
      </div>
    </div>
  </template>
  <VBtn
    v-if="hiddenCount"
    class="margin-xsmall-top"
    color="primary"
    medium
    @click="showAll = !showAll"
  >
    {{ hiddenToggleLabel }}
  </VBtn>
</template>

<script setup>
import { computed, ref } from 'vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import VBadge from '@/components/ui/VBadge/VBadge.vue'
import { pluralize } from '@/helpers/strings.js'
import CheckChips from './CheckChips.vue'
import { isInProject } from '../utils/projectChanges.js'
import { sourceOf } from '../utils/evaluate.js'
import {
  anyPasses,
  isAutomaticPick,
  listedCandidates,
  unlistedCount
} from '../utils/listing.js'
import {
  NOT_IN_PROJECT_LABEL,
  STATUS,
  STATUS_BADGE_COLORS
} from '../constants.js'

// Whether the unlisted candidates are shown too.
const showAll = ref(false)

const props = defineProps({
  // a result row: { index, candidates, noMatch, ... }
  row: {
    type: Object,
    required: true
  },

  // the row's evaluateRow() result
  evaluation: {
    type: Object,
    required: true
  },

  // the id the row exports (matched or selected), else null
  exportedSourceId: {
    type: Number,
    default: null
  },

  // see utils/projectChanges.js
  projectChanges: {
    type: Map,
    required: true
  }
})

const emit = defineEmits(['select-candidate', 'select-none'])

const listed = computed(() =>
  listedCandidates(props.row, props.evaluation, showAll.value)
)

// "None of these" leads when no candidate passes, and is checked then unless
// one is selected (even one set aside by the project scope): the row has no
// Source, whether or not the user said so.
const isNonePassing = computed(() => !anyPasses(props.evaluation))

const isNoneChecked = computed(
  () =>
    props.row.noMatch ||
    (isNonePassing.value &&
      props.exportedSourceId === null &&
      !props.row.fixedSource)
)

const entries = computed(() => {
  const none = { candidate: null }
  return isNonePassing.value
    ? [none, ...listed.value]
    : [...listed.value, none]
})

const hiddenCount = computed(() => unlistedCount(props.row, props.evaluation))

const hiddenToggleLabel = computed(() => {
  const passing = anyPasses(props.evaluation)
  if (showAll.value) {
    return passing
      ? 'Hide those that fail a requirement'
      : 'Hide those with too little agreement'
  }
  const count = hiddenCount.value
  return passing
    ? `Show ${count} that ${pluralize(count, 'fails', 'fail')} a requirement`
    : `Show ${count} with too little agreement`
})

function sourceUrl(id) {
  return `/sources/${id}`
}
</script>

<style scoped>
/* Striped and ruled as .table-striped, so a candidate can be followed across
   to its chips. */
.candidate {
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) 320px;
  align-items: center;
  gap: 8px;
  padding: 2px 4px;
  border-bottom: 1px solid var(--border-color);
}

.candidate:nth-child(odd) {
  background: var(--table-row-bg-odd);
}

.candidate:nth-child(even) {
  background: var(--table-row-bg-even);
}

.candidate-checks {
  display: flex;
  align-items: center;
  gap: 4px;
}

.candidate-failing,
.candidate-failing a {
  color: var(--text-muted-color);
}
</style>
