<template>
  <div class="margin-medium-top">
    <VSpinner
      v-if="isProcessing"
      full-screen
      :legend="progressLegend"
    />

    <div
      v-if="stage === 'input'"
      class="flex-row align-start gap-medium"
    >
      <MatchOptionsPanel
        v-model:options="options"
        @reset="resetOptions"
      >
        <template #source-filter>
          <RestrictToField
            :link="restrictTo"
            :is-stored="isRestrictToStored"
            @update:link="setRestrictTo"
          />
        </template>
      </MatchOptionsPanel>

      <InputPanel
        class="full_width"
        @submit="handleSubmit"
      />
    </div>

    <div
      v-else
      class="flex-row align-start gap-medium"
    >
      <div class="flex-col gap-medium left-column">
        <div class="panel content">
          <VBtn
            circle
            color="primary"
            title="Start over with new citations"
            @click="reset"
          >
            <VIcon
              x-small
              name="reset"
            />
          </VBtn>
        </div>

        <MatchOptionsPanel
          ref="stickyOptionsPanel"
          class="sticky-panel"
          :style="{ maxHeight: optionsMaxHeight && `${optionsMaxHeight}px` }"
          v-model:options="options"
          @reset="resetOptions"
          @refetch="fetchCandidates"
        >
          <template #source-filter>
            <RestrictToField
              :link="restrictTo"
              :is-stored="isRestrictToStored"
              @update:link="setRestrictTo"
            />
          </template>
        </MatchOptionsPanel>
      </div>

      <div class="full_width">
        <SummaryBar
          :evaluations="evaluations"
          :source-ids="exportedSourceIdSet"
          :not-in-project-count="notInProjectCount"
          @download="download"
          @download-unmatched="downloadUnmatched"
        />

        <VPagination
          v-if="pagination.totalPages > 1"
          class="margin-small-bottom"
          :pagination="pagination"
          @next-page="setPage"
        />

        <ResultTable
          :rows="pageItems"
          :evaluations="evaluations"
          :exported-source-ids="exportedSourceIds"
          :column-texts="columnTexts"
          :project-changes="projectChanges"
          v-model:filter="filter"
          @select-candidate="selectCandidate"
          @select-source="selectSource"
          @select-none="selectNone"
          @clear-selection="clearSelection"
          @project-change="setProjectChange"
          @project-lookup="lookUpProjectChange"
        />
      </div>
    </div>
  </div>
</template>

<script setup>
import { computed, markRaw, ref, useTemplateRef, watch } from 'vue'
import { Parser } from '@json2csv/plainjs'
import { Source } from '@/routes/endpoints'
import { downloadTextFile } from '@/helpers/files'
import { stringInline } from '@/helpers/strings.js'
import VSpinner from '@/components/ui/VSpinner.vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import VIcon from '@/components/ui/VIcon/index.vue'
import VPagination from '@/components/pagination.vue'
import { FILTER_ALL, usePagedList } from '@/composables/usePagedList.js'
import { useUserPreferences } from '@/composables/useUserPreferences.js'
import { useDebounce } from '@/composables/useDebounce.js'
import InputPanel from './components/InputPanel.vue'
import MatchOptionsPanel from './components/MatchOptionsPanel.vue'
import SummaryBar from './components/SummaryBar.vue'
import ResultTable from './components/ResultTable.vue'
import RestrictToField from './components/RestrictToField.vue'
import { useRestrictTo } from './composables/useRestrictTo.js'
import { useHeightToWindowBottom } from './composables/useHeightToWindowBottom.js'
import { evaluateRow, sourceOf } from './utils/evaluate.js'
import { isInProject } from './utils/projectChanges.js'
import {
  OPTIONS_PREFERENCE_KEY,
  sameOptions,
  withDefaults
} from './utils/options.js'
import {
  CHUNK_SIZE,
  FIELD,
  FOUND_STATUSES,
  MAX_YEAR_TOLERANCE,
  NOT_FOUND_STATUSES,
  ROW_FILTER,
  ROWS_PER_PAGE,
  defaultOptions
} from './constants.js'

defineOptions({
  name: 'MatchSources'
})

const stage = ref('input') // 'input' or 'results'
const isProcessing = ref(false)
const progressLegend = ref('')
const rows = ref([])
const options = ref(defaultOptions())
const stickyOptionsPanel = useTemplateRef('stickyOptionsPanel')
// see utils/projectChanges.js
const projectChanges = ref(new Map())

const fieldKeys = Object.values(FIELD)

const optionsMaxHeight = useHeightToWindowBottom(stickyOptionsPanel)

const {
  link: restrictTo,
  isStored: isRestrictToStored,
  setLink: setRestrictToLink
} = useRestrictTo()

const { loadPreferences, setPreference } = useUserPreferences()

// The options last used, unless they've been changed already.
loadPreferences()
  .then((preferences) => {
    if (sameOptions(options.value, defaultOptions())) {
      options.value = withDefaults(preferences?.layout?.[OPTIONS_PREFERENCE_KEY])
    }
  })
  .catch(() => {})

const rememberOptions = useDebounce(
  (value) => setPreference(OPTIONS_PREFERENCE_KEY, value),
  1000
)
watch(options, (value) => rememberOptions({ ...value }))

// Parallel to rows. Options apply as they change: every row is judged again
// in the browser (see evaluate.js), without matching again; so do Sources
// added to or removed from the project here.
const evaluations = computed(() =>
  rows.value.map((row) =>
    evaluateRow(row, options.value, projectChanges.value)
  )
)

function matchesFilter(row, filterValue) {
  const evaluation = evaluations.value[row.index]

  // As notInProjectCount: only a Source the row resolves to for export, not
  // an ambiguous row's best guess.
  if (filterValue === ROW_FILTER.NOT_IN_PROJECT) {
    return isOutsideProject(exportedSource(row))
  }
  return evaluation.status === filterValue
}

// Which rows a filter shows is captured when the filter or options change
// (or matching finishes), not recomputed live, so that selecting a Source
// doesn't make the row disappear from under the curator. Options apply
// first: an option change re-captures, and a selected row that no longer
// matches the filter leaves the view (its selection is kept).
const { filter, visibleItems, pageItems, pagination, setPage, refresh } =
  usePagedList(rows, {
    matches: matchesFilter,
    perPage: ROWS_PER_PAGE,
    frozen: true,
    refreshOn: [options]
  })

async function handleSubmit({ rows: submitted }) {
  rows.value = submitted.map(({ input, csvRow }, index) => ({
    index,
    input,
    csvRow,
    isEmpty: !Object.values(input).some((v) => v?.trim()),
    parsed: null,
    candidates: [],
    fixedSource: null,
    noMatch: false // the user said none of the candidates is it
  }))

  stage.value = 'results'
  await fetchCandidates()
}

// Identical rows are matched once.
function inputKey(input) {
  return JSON.stringify(fieldKeys.map((field) => input[field] || ''))
}

async function fetchCandidates() {
  if (stage.value !== 'results') return

  const rowsByKey = new Map()

  rows.value.forEach((row) => {
    if (row.isEmpty) return
    const key = inputKey(row.input)
    if (!rowsByKey.has(key)) rowsByKey.set(key, [])
    rowsByKey.get(key).push(row)
  })

  const keys = [...rowsByKey.keys()]

  isProcessing.value = true

  try {
    for (let start = 0; start < keys.length; start += CHUNK_SIZE) {
      progressLegend.value =
        `Matching ${Math.min(start + CHUNK_SIZE, keys.length)} of ` +
        `${keys.length} unique rows...`

      const chunk = keys.slice(start, start + CHUNK_SIZE)
      const { body } = await Source.match({
        rows: chunk.map((key) => rowsByKey.get(key)[0].input),
        limit_to_project: options.value.limitToProject ? 'true' : 'false',
        year_window: MAX_YEAR_TOLERANCE,
        restrict_to: restrictTo.value || undefined
      })

      body.forEach((result) => {
        rowsByKey.get(chunk[result.index]).forEach((row) => {
          row.parsed = result.parsed
          // Never changed here; not made reactive (thousands of objects).
          row.candidates = markRaw(result.candidates)
        })
      })
    }

    await refreshSelectionsInProject()

    // The server's answer has every change made here (and elsewhere) since.
    projectChanges.value = new Map()
  } catch {
    TW.workbench.alert.create(
      'Matching failed; results may be out of date. Please try again.',
      'error'
    )
  } finally {
    isProcessing.value = false
    refresh()
  }
}

// Whether a selected Source is in the project (and its ProjectSource, to
// remove it) is recorded when it's selected; it may have been added (e.g.
// from the Source filter) since, and the project scope sets aside selections
// that aren't.
//
// @param ids - the selected Sources to look up, by default all of them
async function refreshSelectionsInProject(ids = selectedSourceIds()) {
  if (!ids.length) return

  const found = await Source.filter({ source_id: ids, per: ids.length })
    .then(({ body }) => new Map(body.map((source) => [source.id, source])))
    .catch(() => null)
  if (!found) return

  rows.value.forEach((row) => {
    const source = row.fixedSource && found.get(row.fixedSource.id)
    if (source) {
      row.fixedSource.in_project = source.source_in_project
      row.fixedSource.project_source_id = source.project_source_id ?? undefined
    }
  })
}

function selectedSourceIds() {
  return [
    ...new Set(rows.value.map((row) => row.fixedSource?.id).filter(Boolean))
  ]
}

function setProjectChange({ sourceId, inProject, projectSourceId }) {
  projectChanges.value = new Map(projectChanges.value).set(sourceId, {
    inProject,
    projectSourceId
  })
}

// Records whether a Source is in the project, as the server has it now: after
// an add or remove was refused, e.g. because it was done elsewhere since
// matching.
async function lookUpProjectChange({ sourceId }) {
  const source = await Source.filter({ source_id: [sourceId], per: 1 })
    .then(({ body }) => body[0])
    .catch(() => null)
  if (!source) return

  setProjectChange({
    sourceId,
    inProject: !!source.source_in_project,
    projectSourceId: source.project_source_id ?? undefined
  })
}

// Whether a Source is outside the project now, changes here included.
function isOutsideProject(source) {
  return !!source && !isInProject(source, projectChanges.value)
}

// Changing the Sources matched against matches again.
function setRestrictTo(value) {
  const previous = restrictTo.value
  setRestrictToLink(value)
  if (stage.value === 'results' && restrictTo.value !== previous) {
    fetchCandidates()
  }
}

function selectCandidate({ index, candidate }) {
  rows.value[index].noMatch = false
  rows.value[index].fixedSource = sourceOf(candidate)
}

function selectNone({ index }) {
  rows.value[index].fixedSource = null
  rows.value[index].noMatch = true
}

function selectSource({ index, item }) {
  rows.value[index].noMatch = false
  rows.value[index].fixedSource = {
    id: item.id,
    object_label: item.label,
    in_project: item.is_in_project
  }
  // The autocomplete doesn't give the ProjectSource.
  if (item.is_in_project) refreshSelectionsInProject([item.id])
}

function clearSelection({ index }) {
  rows.value[index].fixedSource = null
  rows.value[index].noMatch = false
}

// The Source each row resolves to for export: ambiguous rows resolve to
// nothing until the curator picks one.
function exportedSource(row) {
  const evaluation = evaluations.value[row.index]
  return FOUND_STATUSES.includes(evaluation.status)
    ? evaluation.source
    : null
}

// Parallel to rows.
const exportedSourceIds = computed(() =>
  rows.value.map((row) => exportedSource(row)?.id ?? null)
)

// Copyable columns: one line per row, every row in input order (whatever
// the filter or page), so they paste back alongside the original sheet.
const columnTexts = computed(() => {
  const lines = (value) => rows.value.map(value).join('\n')

  return {
    status: lines((row) => evaluations.value[row.index].status),
    source: lines((row) =>
      stringInline(plainText(exportedSource(row)?.object_label))
    ),
    sourceId: lines((row) => exportedSource(row)?.id ?? '')
  }
})

// Matched and user selected Sources of the rows the row filter shows, on
// every page (all rows when unfiltered), each once: what the radial sends.
const exportedSourceIdSet = computed(() => [
  ...new Set(
    visibleItems.value
      .map((row) => exportedSourceIds.value[row.index])
      .filter((id) => id != null)
  )
])

const notInProjectCount = computed(() => {
  const ids = new Set()
  visibleItems.value.forEach((row) => {
    const source = exportedSource(row)
    if (isOutsideProject(source)) ids.add(source.id)
  })
  return ids.size
})

// Labels repeat across rows, and the copyable columns are rebuilt on every
// change.
const plainTexts = new Map()

function plainText(html) {
  if (!plainTexts.has(html)) {
    plainTexts.set(
      html,
      new DOMParser().parseFromString(html || '', 'text/html').body.textContent
    )
  }
  return plainTexts.get(html)
}

// Tabular input keeps its columns (csvRow); verbatim lines have none.
function originalColumns(row) {
  const verbatim = FIELD.VERBATIM
  return row.csvRow
    ? { ...row.csvRow }
    : { [verbatim]: row.input[verbatim] || '' }
}

function toCsv(records) {
  return new Parser().parse(records)
}

function download() {
  const records = rows.value.map((row) => {
    const source = exportedSource(row)
    return {
      ...originalColumns(row),
      source_id: source?.id ?? '',
      match_status: evaluations.value[row.index].status,
      source: plainText(source?.object_label)
    }
  })

  downloadTextFile(toCsv(records), 'text/csv', 'matched_sources.csv')
}

function downloadUnmatched() {
  const records = rows.value
    .filter((row) =>
      NOT_FOUND_STATUSES.includes(evaluations.value[row.index].status)
    )
    .map(originalColumns)

  downloadTextFile(toCsv(records), 'text/csv', 'unmatched_sources.csv')
}

function resetOptions() {
  const refetch = options.value.limitToProject !== defaultOptions().limitToProject
  options.value = defaultOptions()
  if (refetch) fetchCandidates()
}

// The options are kept for the next citations.
function reset() {
  stage.value = 'input'
  rows.value = []
  filter.value = FILTER_ALL
}
</script>

<style scoped>
/* Stretched so .sticky-panel has the table's full height to stick within. */
.left-column {
  align-self: stretch;
}

/* No taller than the space below its top (its max-height, see
   useHeightToWindowBottom), scrolling on its own, so that all of it can be
   reached. */
.sticky-panel {
  position: sticky;
  top: 0;
  box-sizing: border-box;
  overflow-y: auto;
}
</style>
