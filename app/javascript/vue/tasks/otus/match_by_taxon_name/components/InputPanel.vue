<template>
  <div class="panel content">
    <h3>Provide names</h3>
    <p class="subtle">
      Paste names (one per line) or drag &amp; drop a CSV file with a
      <code>scientificName</code> column. Maximum 3,000 rows.
    </p>

    <TextFileDropArea
      v-model:text="nameText"
      v-model:too-large="tooLarge"
      placeholder="Paste names here, one per line, or drag a CSV file..."
      autofocus
      :file-to-text="false"
      :max-bytes="DELIMITED_TEXT_MAX_BYTES"
      @file="({ name, text }) => parseCSV(text, name)"
    />

    <div
      v-if="rawLineCount > MAX_ROWS || fileInfo?.truncated"
      class="truncation-warning margin-small-top"
    >
      More than {{ MAX_ROWS.toLocaleString() }} rows provided; only the first {{ MAX_ROWS.toLocaleString() }} will be processed.
    </div>

    <div class="flex-row flex-separate margin-small-top">
      <span class="subtle"
        >{{ nonEmptyCount }} name(s), {{ lineCount }} total row(s)</span
      >
      <VBtn
        color="primary"
        medium
        :disabled="!nonEmptyCount || tooLarge"
        @click="submit"
      >
        Process
      </VBtn>
    </div>

    <div
      v-if="fileInfo"
      class="margin-small-top"
    >
      <span class="subtle">
        Loaded from: {{ fileInfo.name }} ({{ fileInfo.rowCount }} rows)
      </span>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, watch } from 'vue'
import VBtn from '@/components/ui/VBtn/index.vue'
import TextFileDropArea from '@/components/BatchLoad/TextFileDropArea.vue'
import { DelimitedText } from '@/routes/endpoints'
import { DELIMITED_TEXT_MAX_BYTES } from '@/routes/endpoints/DelimitedText.js'
import { MAX_ROWS } from '../constants.js'

const nameText = ref('')
const csvParsedData = ref(null)
const fileInfo = ref(null)
const tooLarge = ref(false)
// The text a loaded file put in the text area.
const loadedText = ref(null)

const emit = defineEmits(['submit'])

// Once the text is no longer the loaded file's, its rows (and its
// truncation) don't go with it.
watch(nameText, (text) => {
  if (loadedText.value !== null && text !== loadedText.value) {
    loadedText.value = null
    csvParsedData.value = null
    fileInfo.value = null
  }
})

const lines = computed(() => nameText.value.split('\n').map((l) => l.trim()))

// Names in the rows that are processed.
const nonEmptyCount = computed(
  () => lines.value.slice(0, MAX_ROWS).filter(Boolean).length
)

// Lines, blank ones included, as rows are cut at MAX_ROWS; trailing blank
// lines aren't counted.
const rawLineCount = computed(() => {
  const text = nameText.value.trimEnd()
  return text ? text.split('\n').length : 0
})

const lineCount = computed(() => Math.min(rawLineCount.value, MAX_ROWS))

function submit() {
  emit('submit', {
    names: lines.value.slice(0, MAX_ROWS),
    csv: csvParsedData.value
  })
}

// A loaded CSV or TSV file: its scientificName column goes into the text
// area, its rows are kept for context.
async function parseCSV(text, fileName) {
  let body

  try {
    // One over MAX_ROWS, so that the truncation warning fires.
    ;({ body } = await DelimitedText.parse(text, { maxRows: MAX_ROWS + 1 }))
  } catch {
    return // AjaxCall shows the server's error
  }

  if (!body.rows.length) {
    TW.workbench.alert.create('CSV file appears empty or has no data rows.', 'error')
    return
  }

  const scientificNameHeader = body.headers.find(
    (h) => h.toLowerCase() === 'scientificname'
  )

  if (scientificNameHeader === undefined) {
    TW.workbench.alert.create('CSV must have a "scientificName" column.', 'error')
    return
  }

  // Rows without a name are kept (as empty lines), so that the rows line up
  // with the file's. One over MAX_ROWS so the truncation warning fires.
  const csvRows = body.rows.slice(0, MAX_ROWS + 1)

  csvParsedData.value = {
    headers: body.headers,
    rows: csvRows
  }

  fileInfo.value = {
    name: fileName,
    rowCount: Math.min(csvRows.length, MAX_ROWS),
    // Counted from the file's rows, not the text's lines: a blank name at
    // the end of the text isn't a line.
    truncated: body.more || csvRows.length > MAX_ROWS
  }

  // A name is one line: a line break inside its (quoted) cell would put the
  // rows after it out of line with their own (we could actually support it, but
  // don't).
  loadedText.value = csvRows
    .map((row) => row[scientificNameHeader].replace(/\s*\n\s*/g, ' '))
    .join('\n')
  nameText.value = loadedText.value
}
</script>

<style scoped>
.subtle {
  color: #888;
  font-size: 0.85em;
}

.truncation-warning {
  color: #8a6d3b;
  background-color: #fcf8e3;
  border: 1px solid #faebcc;
  border-radius: 4px;
  padding: 6px 10px;
  font-size: 0.85em;
}
</style>
