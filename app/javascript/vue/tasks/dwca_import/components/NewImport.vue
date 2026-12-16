<template>
  <BlockLayout :warning="!validate">
    <template #header>
      <h3>New import</h3>
    </template>
    <template #body>
      <VSpinner
        full-screen
        legend="Uploading import..."
        v-if="isUploading"
      />
      <div class="horizontal-left-content">
        <div class="field label-above">
          <label>Description</label>
          <input
            ref="descriptionInputRef"
            type="text"
            v-model="description"
          />
        </div>
        <div class="field label-above margin-small-left">
          <label>Dataset type </label>
          <select v-model="rowType">
            <option
              :value="undefined"
              disabled
            >
              Select a type
            </option>
            <option
              v-for="(value, key) in DATASET_ROW_TYPES"
              :key="key"
              :value="value"
            >
              {{ key }}
            </option>
          </select>
        </div>
        <div class="field label-above margin-small-left">
          <label>Nomenclature code: </label>
          <select v-model="nomenclatureCode">
            <option
              v-for="code in CODES"
              :key="code"
              :value="code"
            >
              {{ code.toUpperCase() }}
            </option>
          </select>
        </div>
      </div>
      <div>
        <VSpinner
          :show-spinner="false"
          :legend="validationMessage"
          :legend-style="VALIDATION_LEGEND_STYLE"
          v-if="!validate"
        />
        <VDropzone
          class="dropzone-card"
          v-help.section.import.dropzone
          ref="dwcDropzone"
          id="dropzone-dropzone"
          url="/import_datasets.json"
          use-custom-dropzone-options
          :dropzone-options="dropzone"
          @vdropzone-success="success"
          @vdropzone-sending="sending"
          @vdropzone-error="error"
          @vdropzone-queue-complete="completeQueue"
          @vdropzone-file-added="addedFile"
        />
      </div>
    </template>
  </BlockLayout>
  <SeparatorOptions ref="separatorOptionsRef" />
</template>

<script setup>
import { computed, ref, nextTick, onMounted } from 'vue'
import { capitalize } from '@/helpers/strings'
import VDropzone from '@/components/dropzone'
import VSpinner from '@/components/ui/VSpinner'
import DATASET_ROW_TYPES from '../const/datasetRowTypes.js'
import CODES from '../const/nomenclatureCodes.js'
import BlockLayout from '@/components/layout/BlockLayout.vue'
import SeparatorOptions from './SeparatorOptions.vue'
import { TYPES_OPTS } from '../const/delimiters'

const emit = defineEmits(['onCreate'])

const nomenclatureCode = ref(CODES.ICZN)
const description = ref('')
const isUploading = ref(false)
const rowType = ref()

const hasDescription = computed(() => description.value.length >= 2)
const hasRowType = computed(() => !!rowType.value)
const validate = computed(() => hasDescription.value && hasRowType.value)
const validationMessage = computed(() =>
  [
    !hasDescription.value && 'fill description field',
    !hasRowType.value && 'select dataset type'
  ]
    .filter(Boolean)
    .join(' and ')
    .replace(/^./, (c) => c.toUpperCase()) + ' first'
)
const dwcDropzone = ref(null)
const delimiterParams = ref(null)
const separatorOptionsRef = ref(null)
const descriptionInputRef = ref(null)

// Raised ~3 lines so it does not overlap the dropzone's "Drop import file here" message.
// The legend is vertically centred in the overlay, a bottom margin of 6em lifts it by 3em
// without positioning it (position: relative + top hid the legend).
const VALIDATION_LEGEND_STYLE = {
  marginBottom: '6em',
  textAlign: 'center'
}

onMounted(() => {
  descriptionInputRef.value?.focus()
})

const dropzone = {
  paramName: 'import_dataset[source]',
  url: '/import_datasets.json',
  uploadMultiple: false,
  autoProcessQueue: false,
  parallelUploads: 1,
  timeout: 600000,
  headers: {
    'X-CSRF-Token': document
      .querySelector('meta[name="csrf-token"]')
      .getAttribute('content')
  },
  dictDefaultMessage: 'Drop import file here',
  acceptedFiles: '.zip,.txt,.csv,.tsv,.xlsx,.ods'
}

function success(file, response) {
  emit('onCreate', response)
  dwcDropzone.value.removeFile(file)
}

function sending(file, xhr, formData) {
  isUploading.value = true
  formData.append('import_dataset[description]', description.value)
  formData.append(
    'import_dataset[import_settings][nomenclatural_code]',
    nomenclatureCode.value
  )

  formData.append('import_dataset[import_settings][row_type]', rowType.value)

  if (delimiterParams.value?.col_sep) {
    formData.append(
      'import_dataset[import_settings][col_sep]',
      delimiterParams.value.col_sep
    )
  }
  if (delimiterParams.value?.quote_char != null) {
    formData.append(
      'import_dataset[import_settings][quote_char]',
      delimiterParams.value.quote_char
    )
  }
}

function completeQueue(file, response) {
  isUploading.value = false
  delimiterParams.value = null
}

function addedFile(file) {
  if (!validate.value) {
    dwcDropzone.value.removeFile(file)
    TW.workbench.alert.create(validationMessage.value, 'error')
    return
  }

  const fileExtension = file.name.split('.').pop().toLowerCase()
  const defaultValues = TYPES_OPTS[fileExtension]

  if (defaultValues) {
    separatorOptionsRef.value
      .show(defaultValues)
      .then((payload) => {
        delimiterParams.value = payload
        dwcDropzone.value.processQueue()
      })
      .catch(() => {
        dwcDropzone.value.removeAllFiles()
      })
  } else {
    nextTick(() => {
      dwcDropzone.value.processQueue()
    })
  }
}

function error(file, error, xhr) {
  if (typeof error === 'string') {
    TW.workbench.alert.create(
      `<span><span data-icon="warning"></span>${error}</span>`,
      'error'
    )
  } else {
    TW.workbench.alert.create(
      Object.keys(error)
        .map(
          (key) => `
        <span><span data-icon="warning"></span>${key}</span>
        <ul>
          <li>${
            Array.isArray(error[key])
              ? error[key].map((line) => capitalize(line)).join('</li><li>')
              : error[key]
          }
          </li>
        </ul>`
        )
        .join(''),
      'error'
    )
  }
  isUploading.value = false
  dwcDropzone.value.removeFile(file)
}
</script>
