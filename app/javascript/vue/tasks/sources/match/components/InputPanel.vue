<template>
  <div class="panel content input-panel">
    <h3>Provide citations</h3>
    <p class="subtle">
      Paste verbatim citations, one per line (no column names needed), paste
      spreadsheet columns including a header row, or drag &amp; drop a
      CSV/TSV file or a file of citations, one per line. Maximum
      {{ MAX_ROWS.toLocaleString() }} rows.
    </p>

    <SampleTable
      class="margin-medium-bottom"
      :groups="SAMPLE_GROUPS"
      :rows="SAMPLE_ROWS"
      :help="FIELD_HELP"
    >
      <p class="subtle">
        Columns are found by these names (case, spaces, and punctuation don't
        matter); other columns are ignored. Give a full citation, its parts,
        or both; a part in its own column is used instead of the one found
        in the full citation.
      </p>
    </SampleTable>

    <TextFileDropArea
      v-model:text="text"
      v-model:file-name="fileName"
      v-model:too-large="tooLarge"
      placeholder="Paste citations here, one per line, or drag a CSV file..."
      autofocus
      :max-bytes="DELIMITED_TEXT_MAX_BYTES"
    />

    <div
      v-if="unrecognizedHeaders"
      class="feedback feedback-warning feedback-thin margin-small-top"
    >
      The first line was read as column names ({{
        unrecognizedHeaders.map(truncate).join(', ')
      }}), but none of them is one of the names above. For a table, name its
      columns in the first line. Citations one per line need no column
      names:
      <template v-if="fileName">
        this file's first line was taken for them because it has no year;
        make the first line <b>verbatim</b>.
      </template>
      <template v-else>paste a single column, without tabs.</template>
    </div>
    <div
      v-else-if="tooLongRows"
      class="feedback feedback-warning feedback-thin margin-small-top"
    >
      Citations and their parts can be at most
      {{ MAX_FIELD_LENGTH.toLocaleString() }} characters. Over that:
      {{ tooLongSummary }}.
    </div>
    <div
      v-else-if="isEmpty"
      class="feedback feedback-warning feedback-thin margin-small-top"
    >
      There are no citations to match.
    </div>

    <div class="horizontal-right-content margin-medium-top">
      <VBtn
        color="primary"
        medium
        :disabled="!canSubmit"
        @click="submit"
      >
        Process
      </VBtn>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, watch } from 'vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import SampleTable from '@/components/BatchLoad/SampleTable.vue'
import TextFileDropArea from '@/components/BatchLoad/TextFileDropArea.vue'
import { DelimitedText } from '@/routes/endpoints'
import { DELIMITED_TEXT_MAX_BYTES } from '@/routes/endpoints/DelimitedText.js'
import {
  FIELD,
  FIELD_HELP,
  MAX_FIELD_LENGTH,
  MAX_ROWS
} from '../constants.js'

const emit = defineEmits(['submit'])

const VERBATIM = FIELD.VERBATIM
const FIELDS = new Set(Object.values(FIELD))

const SAMPLE_GROUPS = [
  { label: 'a full citation', fields: [VERBATIM] },
  {
    label: 'and/or its parts',
    fields: [...FIELDS].filter((f) => f !== VERBATIM)
  }
]

const SAMPLE_ROWS = [
  {
    verbatim:
      'Ritzi, C.M. & Whitaker, J.O., Jr. (2003) Ectoparasites of small mammals from the Newport Chemical Depot, Vermillion County, Indiana. Northeastern Naturalist, 10(2), 149-158.'
  },
  {
    authors: 'Ritzi, C.M. & J.O. Whitaker, Jr.',
    year: '2003',
    journal: 'Northeastern Naturalist',
    volume: '10(2)',
    pages: '149-158'
  }
]

// Rows named in the too long warning.
const TOO_LONG_ROWS_SHOWN = 5

// A year, with or without a suffix (1900, 1900b)
const YEAR = /\b(1[5-9]|20)\d{2}(?!\d)/

const text = ref('')
const fileName = ref(null)
const isParsing = ref(false)
const tooLarge = ref(false)

// Why the last Process didn't go ahead: the headers of a table none of
// whose columns is recognized, rows with a value too long to match, or
// that there was nothing to match.
const unrecognizedHeaders = ref(null)
const tooLongRows = ref(null)
const isEmpty = ref(false)

const canSubmit = computed(
  () => !!text.value.trim() && !isParsing.value && !tooLarge.value
)

// The first TOO_LONG_ROWS_SHOWN of tooLongRows, and how many others.
const tooLongSummary = computed(() => {
  const shown = tooLongRows.value.slice(0, TOO_LONG_ROWS_SHOWN).join('; ')
  const others = tooLongRows.value.length - TOO_LONG_ROWS_SHOWN
  return others > 0 ? `${shown} (and ${others.toLocaleString()} more)` : shown
})

watch([text, fileName], () => {
  unrecognizedHeaders.value = null
  tooLongRows.value = null
  isEmpty.value = false
})

async function submit() {
  isParsing.value = true

  try {
    const result = await readRows()
    if (!result) return
    const { rows, more } = result

    if (!rows.some(({ input }) => Object.values(input).some(Boolean))) {
      isEmpty.value = true
      return
    }

    const tooLong = tooLongDescriptions(rows)
    if (tooLong.length) {
      tooLongRows.value = tooLong
      return
    }

    if (more) {
      TW.workbench.alert.create(
        `More than ${MAX_ROWS.toLocaleString()} rows provided; only the first ${MAX_ROWS.toLocaleString()} are processed.`,
        'notice'
      )
    }

    emit('submit', { rows })
  } catch {
    // AjaxCall shows the server's error.
  } finally {
    isParsing.value = false
  }
}

// { rows, more }: the rows to match (at most MAX_ROWS), as { input, csvRow },
// and whether there were more; null when the text is a table with no
// recognized columns.
//
// A first line of just `verbatim` heads one citation per line. Otherwise tab
// separated text (a spreadsheet paste) is a table with a header row, as is a
// loaded file whose first line has a recognized column name, or no year (a
// file of citations without a header row has one in its first citation);
// anything else is one citation per line.
async function readRows() {
  // TextFileDropArea's line breaks are always '\n'.
  const textLines = text.value.split('\n')
  const firstLineIndex = textLines.findIndex((l) => l.trim())
  const firstLine = textLines[firstLineIndex] || ''
  const isTabular = firstLine.includes('\t')

  if (!isTabular && normalizeHeader(firstLine) === VERBATIM) {
    // The header, and blank lines above it, aren't rows.
    return readVerbatimRows(firstLineIndex + 1)
  }

  if (!isTabular && !fileName.value) {
    return readVerbatimRows()
  }

  const { body } = await DelimitedText.parse(text.value, { maxRows: MAX_ROWS })
  const fieldByHeader = recognizedColumns(body.headers)

  if (fieldByHeader.length) {
    return { rows: tableRows(body.rows, fieldByHeader), more: body.more }
  }

  if (!isTabular && YEAR.test(firstLine)) {
    return readVerbatimRows()
  }

  unrecognizedHeaders.value = body.headers
  return null
}

// { rows, more } of one citation per line, after the first `skip` lines.
// Blank lines are kept (as empty rows), so that copied columns line up with
// the input.
async function readVerbatimRows(skip = 0) {
  const { body } = await DelimitedText.parseLines(text.value, {
    maxRows: MAX_ROWS + skip
  })

  return {
    rows: body.lines.slice(skip).map((line) => ({
      input: { [VERBATIM]: line },
      csvRow: null
    })),
    more: body.more
  }
}

// 'Row 12: title, journal' for each row with a value over
// MAX_FIELD_LENGTH; rows count from 1, after any header row. JavaScript
// counts characters outside the Basic Multilingual Plane twice, Ruby once,
// so the server never gets a value it would refuse.
function tooLongDescriptions(rows) {
  return rows.flatMap(({ input }, index) => {
    const fields = Object.keys(input).filter(
      (field) => input[field].length > MAX_FIELD_LENGTH
    )
    return fields.length ? [`Row ${index + 1}: ${fields.join(', ')}`] : []
  })
}

function tableRows(rows, fieldByHeader) {
  return rows.map((csvRow) => {
    const input = {}
    fieldByHeader.forEach(([header, field]) => {
      if (csvRow[header]) input[field] = csvRow[header]
    })
    return { input, csvRow }
  })
}

// [[header, field]] for the headers that name a field; when two headers
// name the same field the first one is used.
function recognizedColumns(headers) {
  const used = new Set()

  return headers.flatMap((header) => {
    const field = normalizeHeader(header)
    if (!FIELDS.has(field) || used.has(field)) return []
    used.add(field)
    return [[header, field]]
  })
}

function normalizeHeader(header) {
  return header.toLowerCase().replace(/[^a-z]/g, '')
}

function truncate(value) {
  return value.length > 30 ? `${value.slice(0, 30)}…` : value
}
</script>

<style scoped>
.input-panel {
  max-width: 1000px;
}
</style>
